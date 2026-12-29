// DeviceClassificationService.swift
// Handles device classification and updates

import Foundation

// MARK: - Interface Segregation: Classification Protocols

/// Protocol for device classification operations
public protocol DeviceClassifierProtocol {
    func classifyDevice(hostname: String, services: Set<ServiceInfo>) async throws -> Classification
}

/// Protocol for applying classifications to devices
public protocol DeviceClassificationUpdater {
    func applyClassification(for key: String) async throws
}

/// Combined protocol for full classification service
public protocol DeviceClassificationServiceProtocol: DeviceClassifierProtocol, DeviceClassificationUpdater {}

// MARK: - Dedupe Coordinator

/// Debounces classification requests per device key to prevent redundant bursts.
/// Re-implemented using structured-concurrency Tasks instead of DispatchWorkItem.
/// The previous DispatchWorkItem-based variant intermittently failed to execute
/// under the swift-testing runner (classification task occasionally never fired),
/// causing ClassificationDedupeTests to time out. A Task-based debounce keeps
/// scheduling within the cooperative Swift concurrency system while still
/// allowing cancellation by replacing the pending Task.
@MainActor
final class ClassificationDedupeCoordinator {
    private let classificationService: DeviceClassificationService
    private let debounceInterval: TimeInterval
    private var tasks: [String: Task<Void, Never>] = [:]

    init(classificationService: DeviceClassificationService, debounceInterval: TimeInterval = 0.05) {
        self.classificationService = classificationService
        self.debounceInterval = debounceInterval
    }

    func enqueue(key: String) {
        tasks[key]?.cancel()
        let intervalNs = UInt64(debounceInterval * 1_000_000_000)
        tasks[key] = Task { [weak self] in
            // Delay outside MainActor; hop back only for classification
            try? await Task.sleep(nanoseconds: intervalNs)
            guard !Task.isCancelled, let self else { return }
            do {
                try await classificationService.applyClassification(for: key)
            } catch {
                // Intentionally ignore errors; classification is best-effort
            }
            // Cleanup after execution to avoid unbounded dictionary growth
            await MainActor.run { [weak self] in
                self?.tasks[key] = nil
            }
        }
    }
}

/// Service for classifying devices and managing classification updates
@MainActor
public class DeviceClassificationService: DeviceClassificationServiceProtocol {
    private weak var deviceStore: DeviceStore?

    /// Test hook: invoked each time applyClassification enters (after guard success)
    var applyInvocationHandler: ((String) -> Void)?

    public init(repository: DeviceRepository.Repository?) {
        // Legacy constructor for backward compatibility
        // Will be updated to use deviceStore
    }

    public init(deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
    }

    public func updateDeviceStore(_ deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
    }

    /// Classifies a device based on hostname and services
    public func classifyDevice(hostname: String, services: Set<ServiceInfo>) async throws -> Classification {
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
    public func applyClassification(for key: String) async throws {
        guard let deviceStore, let original = deviceStore.getDevice(key: key) else {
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
                (updatedDevice.deviceType == deviceType && classification.confidence > updatedDevice
                    .deviceTypeConfidence)

            if shouldUpdate {
                updatedDevice.deviceType = deviceType
                updatedDevice.deviceTypeConfidence = classification.confidence
                updatedDevice.classificationReason = classification.reason
                deviceStore.updateDevice(key: key, device: updatedDevice, classify: false)
                if let type = updatedDevice.deviceType, let reason = updatedDevice.classificationReason {
                    deviceStore.emitClassificationMutation(
                        key: key,
                        deviceType: type,
                        confidence: updatedDevice.deviceTypeConfidence,
                        reason: reason
                    )
                }
            }
        }
    }

    /// Maps DeviceClassifier.DeviceTypeConfidence to DeviceTypeConfidence
    private func mapConfidence(_ confidence: DeviceClassifier.DeviceTypeConfidence) -> DeviceTypeConfidence {
        switch confidence {
        case .unknown: .unknown
        case .low: .low
        case .medium: .medium
        case .high: .high
        }
    }
}
