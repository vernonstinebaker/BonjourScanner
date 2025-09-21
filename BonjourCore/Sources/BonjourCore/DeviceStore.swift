import Foundation


/// Observable device store that serves as the central in-memory data source for all services
@MainActor
public class DeviceStore: ObservableObject {
    @Published var devices: [String: Device] = [:]

    // Unified mutation stream (repository CRUD + classificationUpdated injections)
    private var mutationContinuation: AsyncStream<DeviceMutation>.Continuation?
    public private(set) lazy var mutationStream: AsyncStream<DeviceMutation> = {
        AsyncStream<DeviceMutation> { continuation in
            mutationContinuation = continuation
        }
    }()

    public func emitClassificationMutation(key: String, deviceType: String?, confidence: DeviceTypeConfidence, reason: String) {
        mutationContinuation?.yield(.classificationUpdated(key: key, deviceType: deviceType, confidence: confidence, reason: reason))
    }

    private let loggingCoordinator: LoggingCoordinator
    private let classificationService: DeviceClassificationService
    private var classificationCoordinator: ClassificationDedupeCoordinator?
    private let repository = DeviceRepository.Repository() // Single source of truth (actor)
    // Removed Combine bridging; using direct continuation
    private var repositoryMutationTask: Task<Void, Never>? = nil

    private let vendorLookup: VendorLookupServiceProtocol

    public init(loggingCoordinator: LoggingCoordinator, classificationService: DeviceClassificationService, vendorLookup: VendorLookupServiceProtocol = VendorLookupService(), loadFromICloud: Bool = true) {
        self.loggingCoordinator = loggingCoordinator
        self.vendorLookup = vendorLookup
        self.classificationService = classificationService
        self.classificationCoordinator = ClassificationDedupeCoordinator(classificationService: classificationService)

        // Prime mutation stream early so any mutations during init (offline loads) are captured
        _ = mutationStream

        // Bridge repository mutation stream into unified continuation
        repositoryMutationTask = Task { [weak self, repository] in
            guard let self else { return }
            for await mutation in repository.mutations {
                _ = await MainActor.run { [weak self] in
                    self?.mutationContinuation?.yield(mutation)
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
    public func getDevice(key: String) -> Device? {
        devices[key]
    }

    /// Updates or inserts a device (incremental; no full repository snapshot reload)
    public func updateDevice(key: String, device: Device, classify: Bool = true) {
        // (isCreate removed – was unused)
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
                        loggingCoordinator.log("⚠️ Classification failed for \(key): \(error.localizedDescription)", level: .warn)
                    }
                }
            }
        }
    }

    /// Removes a device (incremental; no full repository snapshot reload)
    public func removeDevice(key: String) {
        devices.removeValue(forKey: key)
        Task { [repository] in
            await repository.removeDevice(key: key)
        }
    }

    /// Clears all devices (incremental; no full repository snapshot reload)
    public func clear() {
        devices.removeAll()
        Task { [repository] in
            await repository.clear()
        }
    }

    // MARK: - ARP Integration

    /// Updates device with ARP information (MAC address)
    public func updateDeviceWithARPInfo(ip: String, mac: String) {
        loggingCoordinator.log("🔍 updateDeviceWithARPInfo called for IP: \(ip), MAC: \(mac)", level: .trace)

        // Use current snapshot to compute changes
        if let existingKey = findDeviceKeyByIP(ip) {
            loggingCoordinator.log("🔗 Found existing device for IP \(ip): \(existingKey)", level: .debug)
            guard var existingDevice = devices[existingKey] else { return }

            // Update MAC if not already set
            if existingDevice.mac == nil {
                existingDevice.mac = mac
                loggingCoordinator.log("🔗 Updated \(existingKey) with MAC: \(mac)", level: .info)

                // Trigger vendor lookup for new MAC
                updateDeviceWithVendorInfo(key: existingKey, mac: mac)
            }

            // Update lastSeen to confirm device is online
            existingDevice.lastSeen = Date()
            loggingCoordinator.log("🔗 Confirmed \(existingKey) is online via ARP", level: .debug)

            updateDevice(key: existingKey, device: existingDevice)

        } else {
            loggingCoordinator.log("🆕 Creating new device for IP: \(ip)", level: .info)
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
            loggingCoordinator.log("🆕 Created ARP device: \(deviceKey) (MAC: \(mac))", level: .info)

            // Trigger vendor lookup
            updateDeviceWithVendorInfo(key: deviceKey, mac: mac)
        }
    }

    /// Updates device with vendor information using injected vendor lookup service
    private func updateDeviceWithVendorInfo(key: String, mac: String) {
        Task(priority: .utility) { [weak self] in
            guard let self else { return }
            // Capture current device (must read on MainActor)
            let deviceSnapshot = await MainActor.run { self.devices[key] }
            guard let current = deviceSnapshot, current.vendor == nil, let macValue = current.mac ?? mac as String? else { return }
            let vendor = await vendorLookup.lookup(mac: macValue)
            guard let foundVendor = vendor else { return }
            await MainActor.run { [foundVendor] in
                // Re-check still unset before applying to avoid stomping updates
                if var latest = self.devices[key], latest.vendor == nil {
                    latest.vendor = foundVendor
                    self.updateDevice(key: key, device: latest)
                    self.loggingCoordinator.log("🏢 Updated \(key) with vendor: \(foundVendor)", level: .info)
                } else {
                    self.loggingCoordinator.log("🏢 Skipped vendor update for \(key) (already set)", level: .debug)
                }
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
    public func updateDeviceWithBonjourInfo(key: String, hostname: String, ips: Set<String>, services: Set<ServiceInfo>, modelHint: String? = nil) {
        // First, try to find existing device by IP to prevent duplicates
        var targetKey = key
        var existingDevice: Device?

        // Check if any of the IPs already exist in another device
        for ip in ips {
            if let foundKey = findDeviceKeyByIP(ip) {
                targetKey = foundKey
                existingDevice = devices[foundKey]
                loggingCoordinator.log("🔗 Found existing device by IP \(ip), merging with key: \(targetKey)", level: .debug)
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
            loggingCoordinator.log("📡 Created Bonjour device: \(targetKey) (\(services.count) services)", level: .info)
        } else {
            loggingCoordinator.log("🔄 Updated Bonjour device: \(targetKey) (+\(services.count) services)", level: .debug)
        }
    }

    // MARK: - Offline Data Integration

    /// Merges offline devices with current store, preserving timestamps
    public func mergeOfflineDevices(_ offlineDevices: [String: Device]) {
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
            loggingCoordinator.log("🔄 Merged \(mergedCount) offline devices", level: .info)
        }
    }

    // MARK: - Query Operations

    /// Finds device by IP address (from snapshot)
    public func findDeviceByIP(_ ip: String) -> (key: String, device: Device)? {
        if let key = findDeviceKeyByIP(ip), let device = devices[key] {
            return (key, device)
        }
        return nil
    }

    /// Checks if device exists (from snapshot)
    public func contains(key: String) -> Bool {
        devices[key] != nil
    }
}
