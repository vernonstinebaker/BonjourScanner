import Foundation
import Combine

/// Observable device store that serves as the central in-memory data source for all services
@MainActor
class DeviceStore: ObservableObject {
    @Published var devices: [String: Device] = [:]

    // Mutation stream: repository emits core CRUD; local subject injects classificationUpdated
    private let mutationSubject = PassthroughSubject<DeviceMutation, Never>()
    var mutationPublisher: AnyPublisher<DeviceMutation, Never> { mutationSubject.eraseToAnyPublisher() }
    func emitClassificationMutation(key: String, deviceType: String?, confidence: DeviceTypeConfidence, reason: String) {
        mutationSubject.send(.classificationUpdated(key: key, deviceType: deviceType, confidence: confidence, reason: reason))
    }
    public private(set) lazy var mutationStream: AsyncStream<DeviceMutation> = {
        class StreamBridge {
            var continuation: AsyncStream<DeviceMutation>.Continuation?
            func send(_ m: DeviceMutation) { continuation?.yield(m) }
            func finish() { continuation?.finish() }
        }
        let bridge = StreamBridge()
        let stream = AsyncStream<DeviceMutation> { continuation in
            bridge.continuation = continuation
        }
        // Attach Combine sink (non-Sendable) confined to MainActor lifecycle
        mutationBridgeCancellable = mutationPublisher.sink { mutation in
            bridge.send(mutation)
        }
        return stream
    }()

    private let loggingCoordinator: LoggingCoordinator
    private let classificationService: DeviceClassificationService
    private var classificationCoordinator: ClassificationDedupeCoordinator?
    private let repository = DeviceRepository.Repository() // Single source of truth (actor)
    private var mutationBridgeCancellable: AnyCancellable? // Retains sink bridging Combine -> AsyncStream
    private var repositoryMutationTask: Task<Void, Never>? = nil

    init(loggingCoordinator: LoggingCoordinator, classificationService: DeviceClassificationService, loadFromICloud: Bool = true) {
        self.loggingCoordinator = loggingCoordinator
        self.classificationService = classificationService
        self.classificationCoordinator = ClassificationDedupeCoordinator(classificationService: classificationService)

        // Prime mutation stream early so any mutations during init (offline loads) are captured
        _ = mutationStream

        // Bridge repository mutation stream into local subject
        repositoryMutationTask = Task { [weak self, repository] in
            guard let self else { return }
            for await mutation in repository.mutations {
                await MainActor.run { [weak self] in
                    self?.mutationSubject.send(mutation)
                }
            }
        }

        // Load devices from iCloud KV store at initialization (optional)
        if loadFromICloud {
            loadFromiCloud()
        }
    }

    /// Loads devices from iCloud Key-Value store
    private func loadFromiCloud() {
        loggingCoordinator.log("📥 DeviceStore: Loading devices from iCloud KV store")

        let kvStore = ICloudKeyValueStore.shared

        // Ensure we have the latest data from iCloud
        kvStore.synchronize()

        // Load offline devices from KV store
        if let offlineDevices = kvStore.loadDevices() {
            loggingCoordinator.log("📥 DeviceStore: Loaded \(offlineDevices.count) devices from iCloud")

            // Merge offline devices into current store (writes through repository)
            mergeOfflineDevices(offlineDevices)

            loggingCoordinator.log("📥 DeviceStore: Successfully loaded and merged \(offlineDevices.count) devices")
        } else {
            loggingCoordinator.log("📥 DeviceStore: No devices found in iCloud (first run or empty)")
        }
    }

    // MARK: - Device Operations

    /// Gets a specific device by key (from current snapshot)
    func getDevice(key: String) -> Device? {
        devices[key]
    }

    /// Updates or inserts a device (incremental; no full repository snapshot reload)
    func updateDevice(key: String, device: Device, classify: Bool = true) {
        let isCreate = devices[key] == nil
        devices[key] = device
        // Repository will emit mutation which we bridge back; no direct send here
        Task { [repository] in
            await repository.updateDevice(key: key, device: device)
        }
        if classify {
            if let coordinator = classificationCoordinator {
                coordinator.enqueue(key: key)
            } else {
                Task {
                    do {
                        try await classificationService.applyClassification(for: key)
                    } catch {
                        loggingCoordinator.log("⚠️ Classification failed for \(key): \(error.localizedDescription)")
                    }
                }
            }
        }
    }

    /// Removes a device (incremental; no full repository snapshot reload)
    func removeDevice(key: String) {
        devices.removeValue(forKey: key)
        Task { [repository] in
            await repository.removeDevice(key: key)
        }
    }

    /// Clears all devices (incremental; no full repository snapshot reload)
    func clear() {
        devices.removeAll()
        Task { [repository] in
            await repository.clear()
        }
    }

    // MARK: - ARP Integration

    /// Updates device with ARP information (MAC address)
    func updateDeviceWithARPInfo(ip: String, mac: String) {
        loggingCoordinator.log("🔍 updateDeviceWithARPInfo called for IP: \(ip), MAC: \(mac)")

        // Use current snapshot to compute changes
        if let existingKey = findDeviceKeyByIP(ip) {
            loggingCoordinator.log("🔗 Found existing device for IP \(ip): \(existingKey)")
            guard var existingDevice = devices[existingKey] else { return }

            // Update MAC if not already set
            if existingDevice.mac == nil {
                existingDevice.mac = mac
                loggingCoordinator.log("🔗 Updated \(existingKey) with MAC: \(mac)")

                // Trigger vendor lookup for new MAC
                updateDeviceWithVendorInfo(key: existingKey, mac: mac)
            }

            // Update lastSeen to confirm device is online
            existingDevice.lastSeen = Date()
            loggingCoordinator.log("🔗 Confirmed \(existingKey) is online via ARP")

            updateDevice(key: existingKey, device: existingDevice)

        } else {
            loggingCoordinator.log("🆕 Creating new device for IP: \(ip)")
            // Create new device stub with ARP info
            let deviceKey = ip // Use IP as key for ARP-only devices
            let newDevice = Device(
                hostname: "Unknown",
                ips: [ip],
                services: [],
                mac: mac,
                vendor: nil,
                deviceType: nil,
                modelHint: nil,
                firstSeen: Date(),
                lastSeen: Date(),
                discoveryMethod: .arp
            )

            updateDevice(key: deviceKey, device: newDevice)
            loggingCoordinator.log("🆕 Created ARP device: \(deviceKey) (MAC: \(mac))")

            // Trigger vendor lookup
            updateDeviceWithVendorInfo(key: deviceKey, mac: mac)
        }
    }

    /// Updates device with vendor information (async, off-main)
    private func updateDeviceWithVendorInfo(key: String, mac: String) {
        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            // Snapshot device to avoid racing while doing lookup
            let (deviceSnapshot, vendor): (Device?, String?) = await MainActor.run {
                guard let current = self.devices[key], current.vendor == nil else { return (nil, nil) }
                let loader = OUILoader()
                let found = loader.getVendorSync(for: mac)
                return (current, found)
            }
            guard let deviceSnapshot, let vendor else { return }
            var updated = deviceSnapshot
            updated.vendor = vendor
            await MainActor.run { [updated] in
                self.updateDevice(key: key, device: updated)
                self.loggingCoordinator.log("🏢 Updated \(key) with vendor: \(vendor)")
            }
        }
    }

    /// Finds device key by IP address
    private func findDeviceKeyByIP(_ ip: String) -> String? {
        for (key, device) in devices {
            if device.ips.contains(ip) {
                return key
            }
        }
        return nil
    }

    // MARK: - Bonjour Integration

    /// Updates device with Bonjour service information
    func updateDeviceWithBonjourInfo(key: String, hostname: String, ips: Set<String>, services: Set<ServiceInfo>, modelHint: String? = nil) {
        // First, try to find existing device by IP to prevent duplicates
        var targetKey = key
        var existingDevice: Device?

        // Check if any of the IPs already exist in another device
        for ip in ips {
            if let foundKey = findDeviceKeyByIP(ip) {
                targetKey = foundKey
                existingDevice = devices[foundKey]
                loggingCoordinator.log("🔗 Found existing device by IP \(ip), merging with key: \(targetKey)")
                break
            }
        }

        // If no existing device found by IP, check by the provided key
        if existingDevice == nil {
            existingDevice = devices[targetKey]
        }

        let now = Date()

        let device = existingDevice ?? Device(
            hostname: hostname,
            ips: [],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            firstSeen: now,
            lastSeen: now,
            discoveryMethod: .bonjour
        )

        var updatedDevice = device
        updatedDevice.hostname = hostname
        updatedDevice.ips.formUnion(ips)
        updatedDevice.services.formUnion(services)
        if let modelHint = modelHint {
            updatedDevice.modelHint = modelHint
        }
        updatedDevice.lastSeen = now

        updateDevice(key: targetKey, device: updatedDevice)

        if existingDevice == nil {
            loggingCoordinator.log("📡 Created Bonjour device: \(targetKey) (\(services.count) services)")
        } else {
            loggingCoordinator.log("🔄 Updated Bonjour device: \(targetKey) (+\(services.count) services)")
        }
    }

    // MARK: - Offline Data Integration

    /// Merges offline devices with current store, preserving timestamps
    func mergeOfflineDevices(_ offlineDevices: [String: Device]) {
        var mergedCount = 0

        for (key, offlineDevice) in offlineDevices {
            if let existingDevice = devices[key] {
                // Merge existing device with offline data
                var mergedDevice = existingDevice

                // Preserve firstSeen date (keep the earlier one)
                if let offlineFirstSeen = offlineDevice.firstSeen,
                   let existingFirstSeen = existingDevice.firstSeen,
                   offlineFirstSeen < existingFirstSeen {
                    mergedDevice.firstSeen = offlineFirstSeen
                } else if offlineDevice.firstSeen != nil && existingDevice.firstSeen == nil {
                    mergedDevice.firstSeen = offlineDevice.firstSeen
                }

                // Merge IPs and services
                mergedDevice.ips.formUnion(offlineDevice.ips)
                mergedDevice.services.formUnion(offlineDevice.services)

                // Update other fields if missing
                if mergedDevice.mac == nil { mergedDevice.mac = offlineDevice.mac }
                if mergedDevice.vendor == nil { mergedDevice.vendor = offlineDevice.vendor }
                if mergedDevice.deviceType == nil { mergedDevice.deviceType = offlineDevice.deviceType }
                if mergedDevice.modelHint == nil { mergedDevice.modelHint = offlineDevice.modelHint }

                // Clear lastSeen for merged offline devices so they appear offline until confirmed
                mergedDevice.lastSeen = nil

                updateDevice(key: key, device: mergedDevice)
                mergedCount += 1

            } else {
                // Add offline device that doesn't exist locally
                var offlineDeviceCopy = offlineDevice
                offlineDeviceCopy.lastSeen = nil
                updateDevice(key: key, device: offlineDeviceCopy)
                mergedCount += 1
            }
        }

        if mergedCount > 0 {
            loggingCoordinator.log("🔄 Merged \(mergedCount) offline devices")
        }
    }

    // MARK: - Query Operations

    /// Finds device by IP address (from snapshot)
    func findDeviceByIP(_ ip: String) -> (key: String, device: Device)? {
        if let key = findDeviceKeyByIP(ip), let device = devices[key] {
            return (key, device)
        }
        return nil
    }

    /// Checks if device exists (from snapshot)
    func contains(key: String) -> Bool {
        devices[key] != nil
    }
}
