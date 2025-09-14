// DeviceClassificationService.swift
// Handles device classification and updates

import Foundation

// MARK: - Interface Segregation: Classification Protocols

/// Protocol for device classification operations
protocol DeviceClassifierProtocol {
    func classifyDevice(hostname: String, services: Set<ServiceInfo>) async throws -> Classification
}

/// Protocol for applying classifications to devices
protocol DeviceClassificationUpdater {
    func applyClassification(for key: String) async throws
}

/// Combined protocol for full classification service
protocol DeviceClassificationServiceProtocol: DeviceClassifierProtocol, DeviceClassificationUpdater {}

// MARK: - Dedupe Coordinator
/// Debounces classification requests per device key to prevent redundant bursts.
/// Implementation switched from Task.sleep-based debounce to DispatchWorkItem
/// to avoid intermittent cancellation under heavy structured-concurrency test
/// loads (fixes flaky ClassificationDedupeTests on macOS).
@MainActor
final class ClassificationDedupeCoordinator {
    private let classificationService: DeviceClassificationService
    private let debounceInterval: TimeInterval
    private var workItems: [String: DispatchWorkItem] = [:]

    init(classificationService: DeviceClassificationService, debounceInterval: TimeInterval = 0.05) {
        self.classificationService = classificationService
        self.debounceInterval = debounceInterval
    }

    func enqueue(key: String) {
        if let existing = workItems[key] { existing.cancel() }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await self.classificationService.applyClassification(for: key)
                } catch {
                    // Intentionally ignore errors; classification is best-effort
                }
            }
        }
        workItems[key] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + debounceInterval, execute: item)
    }
}

/// Service for classifying devices and managing classification updates
@MainActor
class DeviceClassificationService: DeviceClassificationServiceProtocol {
    private weak var deviceStore: DeviceStore?

    // Test hook: invoked each time applyClassification enters (after guard success)
    var applyInvocationHandler: ((String) -> Void)?

    init(repository: DeviceRepository.Repository?) {
        // Legacy constructor for backward compatibility
        // Will be updated to use deviceStore
    }

    init(deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
    }

    func updateDeviceStore(_ deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
    }

    /// Classifies a device based on hostname and services
    func classifyDevice(hostname: String, services: Set<ServiceInfo>) async throws -> Classification {
        let device = deviceStore?.getDevice(key: hostname)
        let ctx = DeviceClassifier.Context(
            hostname: hostname,
            vendor: device?.vendor,
            modelHint: device?.modelHint,
            services: services
        )
        let result = DeviceClassifier.classify(ctx)

        // Map DeviceClassifier confidence to our DeviceTypeConfidence
        let confidence = mapConfidence(result.confidence)
        return Classification(type: result.type, confidence: confidence, reason: result.reason)
    }

    /// Applies classification to a device and updates it in the device store
    func applyClassification(for key: String) async throws {
        guard let deviceStore = deviceStore, let original = deviceStore.getDevice(key: key) else {
            throw BonjourScannerError.repositoryAccessFailed(key: key)
        }
        applyInvocationHandler?(key)

        // Compute classification based on original snapshot (services unlikely to change drastically)
        let classification = try await classifyDevice(hostname: original.hostname, services: original.services)

        // Re-fetch latest device to merge in any concurrent vendor/MAC updates before applying classification.
        let latest = deviceStore.getDevice(key: key) ?? original
        var updatedDevice = latest

        if let deviceType = classification.type {
            let shouldUpdate = updatedDevice.deviceType == nil ||
                               updatedDevice.deviceType != deviceType ||
                               classification.confidence > updatedDevice.deviceTypeConfidence ||
                               (updatedDevice.deviceType == deviceType && classification.confidence > updatedDevice.deviceTypeConfidence)

            if shouldUpdate {
                updatedDevice.deviceType = deviceType
                updatedDevice.deviceTypeConfidence = classification.confidence
                updatedDevice.classificationReason = classification.reason
                deviceStore.updateDevice(key: key, device: updatedDevice, classify: false)
                if let type = updatedDevice.deviceType, let reason = updatedDevice.classificationReason {
                    deviceStore.emitClassificationMutation(key: key, deviceType: type, confidence: updatedDevice.deviceTypeConfidence, reason: reason)
                }
            }
        }
    }

    /// Maps DeviceClassifier.DeviceTypeConfidence to DeviceTypeConfidence
    private func mapConfidence(_ confidence: DeviceClassifier.DeviceTypeConfidence) -> DeviceTypeConfidence {
        switch confidence {
        case .unknown: return .unknown
        case .low: return .low
        case .medium: return .medium
        case .high: return .high
        }
    }
}
