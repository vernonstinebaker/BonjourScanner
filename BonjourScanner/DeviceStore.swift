import Foundation
import Combine

/// Observable device store that serves as the central data source for all services
class DeviceStore: ObservableObject {
    @Published var devices: [String: Device] = [:]

    private let repository: DeviceRepository.Repository
    private let loggingCoordinator: LoggingCoordinator

    init(repository: DeviceRepository.Repository, loggingCoordinator: LoggingCoordinator) {
        self.repository = repository
        self.loggingCoordinator = loggingCoordinator
    }

    // MARK: - Device Operations

    /// Gets all devices from the store
    func getDevices() async -> [String: Device] {
        await repository.getDevices()
    }

    /// Gets a specific device by key
    func getDevice(key: String) async -> Device? {
        await repository.getDevice(key: key)
    }

    /// Updates or inserts a device
    func updateDevice(key: String, device: Device) async {
        await repository.updateDevice(key: key, device: device)

        // Update published property on main actor
        let updatedDevices = await repository.getDevices()
        await MainActor.run {
            self.devices = updatedDevices
        }
    }

    /// Removes a device
    func removeDevice(key: String) async {
        await repository.removeDevice(key: key)

        // Update published property on main actor
        let updatedDevices = await repository.getDevices()
        await MainActor.run {
            self.devices = updatedDevices
        }
    }

    /// Clears all devices
    func clear() async {
        await repository.clear()

        // Update published property on main actor
        await MainActor.run {
            self.devices.removeAll()
        }
    }

    // MARK: - ARP Integration

    /// Updates device with ARP information (MAC address)
    func updateDeviceWithARPInfo(ip: String, mac: String) async {
        loggingCoordinator.log("🔍 updateDeviceWithARPInfo called for IP: \(ip), MAC: \(mac)")

        // Find existing device by IP
        if let existingDevice = await repository.findDeviceByIP(ip) {
            loggingCoordinator.log("🔗 Found existing device for IP \(ip): \(existingDevice.key)")
            var updatedDevice = existingDevice.device

            // Update MAC if not already set
            if updatedDevice.mac == nil {
                updatedDevice.mac = mac
                loggingCoordinator.log("🔗 Updated \(existingDevice.key) with MAC: \(mac)")

                // Trigger vendor lookup for new MAC
                await updateDeviceWithVendorInfo(key: existingDevice.key, mac: mac)
            }

            // Update lastSeen to confirm device is online
            updatedDevice.lastSeen = Date()
            loggingCoordinator.log("🔗 Confirmed \(existingDevice.key) is online via ARP")

            await updateDevice(key: existingDevice.key, device: updatedDevice)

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
                lastSeen: Date()
            )

            await updateDevice(key: deviceKey, device: newDevice)
            loggingCoordinator.log("🆕 Created ARP device: \(deviceKey) (MAC: \(mac))")

            // Trigger vendor lookup
            await updateDeviceWithVendorInfo(key: deviceKey, mac: mac)
        }
    }

    /// Updates device with vendor information
    private func updateDeviceWithVendorInfo(key: String, mac: String) async {
        guard let device = await repository.getDevice(key: key) else { return }

        // Get vendor synchronously to avoid continuation issues
        let ouiLoader = OUILoader()
        let vendor = ouiLoader.getVendorSync(for: mac)

        // Update device if vendor was found
        if let vendor = vendor, device.vendor == nil {
            var updatedDevice = device
            updatedDevice.vendor = vendor
            await updateDevice(key: key, device: updatedDevice)
            loggingCoordinator.log("🏢 Updated \(key) with vendor: \(vendor)")
        }
    }

    // MARK: - Bonjour Integration

    /// Updates device with Bonjour service information
    func updateDeviceWithBonjourInfo(key: String, hostname: String, ips: Set<String>, services: Set<ServiceInfo>, modelHint: String? = nil) async {
        // First, try to find existing device by IP to prevent duplicates
        var targetKey = key
        var existingDevice: Device?

        // Check if any of the IPs already exist in another device
        for ip in ips {
            if let found = await repository.findDeviceByIP(ip) {
                targetKey = found.key
                existingDevice = found.device
                loggingCoordinator.log("🔗 Found existing device by IP \(ip), merging with key: \(targetKey)")
                break
            }
        }

        // If no existing device found by IP, check by the provided key
        if existingDevice == nil {
            existingDevice = await repository.getDevice(key: targetKey)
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
            lastSeen: now
        )

        var updatedDevice = device
        updatedDevice.hostname = hostname
        updatedDevice.ips.formUnion(ips)
        updatedDevice.services.formUnion(services)
        if let modelHint = modelHint {
            updatedDevice.modelHint = modelHint
        }
        updatedDevice.lastSeen = now

        await updateDevice(key: targetKey, device: updatedDevice)

        if existingDevice == nil {
            loggingCoordinator.log("📡 Created Bonjour device: \(targetKey) (\(services.count) services)")
        } else {
            loggingCoordinator.log("🔄 Updated Bonjour device: \(targetKey) (+\(services.count) services)")
        }
    }

    // MARK: - Offline Data Integration

    /// Merges offline devices with current store, preserving timestamps
    func mergeOfflineDevices(_ offlineDevices: [String: Device]) async {
        var mergedCount = 0

        for (key, offlineDevice) in offlineDevices {
            if let existingDevice = await repository.getDevice(key: key) {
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

                await updateDevice(key: key, device: mergedDevice)
                mergedCount += 1

            } else {
                // Add offline device that doesn't exist locally
                // Clear lastSeen for offline devices so they appear offline until confirmed
                var offlineDeviceCopy = offlineDevice
                offlineDeviceCopy.lastSeen = nil
                await updateDevice(key: key, device: offlineDeviceCopy)
                mergedCount += 1
            }
        }

        if mergedCount > 0 {
            loggingCoordinator.log("🔄 Merged \(mergedCount) offline devices")
        }
    }

    // MARK: - Query Operations

    /// Finds device by IP address
    func findDeviceByIP(_ ip: String) async -> (key: String, device: Device)? {
        await repository.findDeviceByIP(ip)
    }

    /// Checks if device exists
    func contains(key: String) async -> Bool {
        await repository.contains(key: key)
    }
}