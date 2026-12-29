import Foundation
import Observation

/// Observable device store that serves as the central in-memory data source for all services.
@MainActor
@Observable
public final class DeviceStore {
    public var devices: [String: Device] = [:]

    @ObservationIgnored
    private var mutationContinuation: AsyncStream<DeviceMutation>.Continuation?
    @ObservationIgnored
    public private(set) lazy var mutationStream: AsyncStream<DeviceMutation> =
        AsyncStream<DeviceMutation> { continuation in
            mutationContinuation = continuation
        }

    @ObservationIgnored let loggingCoordinator: LoggingCoordinator
    @ObservationIgnored private let classificationService: DeviceClassificationService
    @ObservationIgnored private var classificationCoordinator: ClassificationDedupeCoordinator?
    @ObservationIgnored private let repository = DeviceRepository.Repository()
    @ObservationIgnored private var repositoryMutationTask: Task<Void, Never>?
    @ObservationIgnored let vendorLookup: VendorLookupServiceProtocol

    public init(
        loggingCoordinator: LoggingCoordinator,
        classificationService: DeviceClassificationService,
        vendorLookup: VendorLookupServiceProtocol = VendorLookupService(),
        loadFromICloud: Bool = true
    ) {
        self.loggingCoordinator = loggingCoordinator
        self.vendorLookup = vendorLookup
        self.classificationService = classificationService
        classificationCoordinator = ClassificationDedupeCoordinator(classificationService: classificationService)

        _ = mutationStream
        repositoryMutationTask = Task { [weak self, repository] in
            guard let self else { return }
            for await mutation in repository.mutations {
                _ = await MainActor.run { [weak self] in
                    self?.mutationContinuation?.yield(mutation)
                }
            }
        }

        if loadFromICloud {
            loadFromiCloud()
        }
    }

    public func emitClassificationMutation(
        key: String,
        deviceType: String?,
        confidence: DeviceTypeConfidence,
        reason: String
    ) {
        mutationContinuation?.yield(
            .classificationUpdated(key: key, deviceType: deviceType, confidence: confidence, reason: reason)
        )
    }

    private func loadFromiCloud() {
        loggingCoordinator.log("📥 DeviceStore: Loading devices from iCloud KV store")
        let kvStore = ICloudKeyValueStore.shared
        kvStore.synchronize()
        if let offlineDevices = kvStore.loadDevices() {
            loggingCoordinator.log("📥 DeviceStore: Loaded \(offlineDevices.count) devices from iCloud")
            mergeOfflineDevices(offlineDevices)
            loggingCoordinator.log("📥 DeviceStore: Successfully loaded and merged \(offlineDevices.count) devices")
        } else {
            loggingCoordinator.log("📥 DeviceStore: No devices found in iCloud (first run or empty)")
        }
    }

    // MARK: - Device Operations

    public func getDevice(key: String) -> Device? {
        devices[key]
    }

    public func updateDevice(key: String, device: Device, classify: Bool = true) {
        devices[key] = device
        Task { [repository] in
            await repository.updateDevice(key: key, device: device)
        }
        guard classify else { return }
        if let coordinator = classificationCoordinator {
            coordinator.enqueue(key: key)
        } else {
            Task {
                do {
                    try await classificationService.applyClassification(for: key)
                } catch {
                    loggingCoordinator.log(
                        "⚠️ Classification failed for \(key): \(error.localizedDescription)",
                        level: .warn
                    )
                }
            }
        }
    }

    public func removeDevice(key: String) {
        devices.removeValue(forKey: key)
        Task { [repository] in
            await repository.removeDevice(key: key)
        }
    }

    public func clear() {
        devices.removeAll()
        Task { [repository] in
            await repository.clear()
        }
    }

    // MARK: - Query Operations

    func findDeviceKeyByIP(_ ip: String) -> String? {
        for (key, device) in devices where device.ips.contains(ip) {
            return key
        }
        return nil
    }

    public func findDeviceByIP(_ ip: String) -> (key: String, device: Device)? {
        guard let key = findDeviceKeyByIP(ip), let device = devices[key] else { return nil }
        return (key, device)
    }

    public func contains(key: String) -> Bool {
        devices[key] != nil
    }
}
