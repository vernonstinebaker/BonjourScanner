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

/// Service for classifying devices and managing classification updates
class DeviceClassificationService: DeviceClassificationServiceProtocol {
    private weak var deviceStore: DeviceStore?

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
        guard let deviceStore = deviceStore, let device = deviceStore.getDevice(key: key) else {
            throw BonjourScannerError.repositoryAccessFailed(key: key)
        }

        var updatedDevice = device
        let classification = try await classifyDevice(hostname: device.hostname, services: device.services)

        if let deviceType = classification.type {
            let shouldUpdate = device.deviceType == nil ||
                                device.deviceType != deviceType ||
                                classification.confidence > device.deviceTypeConfidence ||
                                (device.deviceType == deviceType && classification.confidence > device.deviceTypeConfidence)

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