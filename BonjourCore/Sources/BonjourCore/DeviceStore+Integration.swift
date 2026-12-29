import Foundation

@MainActor
public extension DeviceStore {
    // MARK: - ARP Integration

    func updateDeviceWithARPInfo(ip: String, mac: String) {
        loggingCoordinator.log("🔍 updateDeviceWithARPInfo called for IP: \(ip), MAC: \(mac)", level: .trace)

        if let existingKey = findDeviceKeyByIP(ip) {
            loggingCoordinator.log("🔗 Found existing device for IP \(ip): \(existingKey)", level: .debug)
            guard var existingDevice = devices[existingKey] else { return }
            if existingDevice.mac == nil {
                existingDevice.mac = mac
                loggingCoordinator.log("🔗 Updated \(existingKey) with MAC: \(mac)", level: .info)
                updateDeviceWithVendorInfo(key: existingKey, mac: mac)
            }
            existingDevice.lastSeen = Date()
            updateDevice(key: existingKey, device: existingDevice)
        } else {
            loggingCoordinator.log("🆕 Creating new device for IP: \(ip)", level: .info)
            let newDevice = Device(
                hostname: "Unknown",
                ips: [ip],
                services: [],
                mac: mac,
                firstSeen: Date(),
                lastSeen: Date(),
                discoveryMethod: .arp
            )
            updateDevice(key: ip, device: newDevice)
            loggingCoordinator.log("🆕 Created ARP device: \(ip) (MAC: \(mac))", level: .info)
            updateDeviceWithVendorInfo(key: ip, mac: mac)
        }
    }

    private func updateDeviceWithVendorInfo(key: String, mac: String) {
        Task(priority: .utility) { [weak self] in
            guard let self else { return }
            let deviceSnapshot = await MainActor.run { self.devices[key] }
            guard let current = deviceSnapshot, current.vendor == nil else { return }
            let macValue = current.mac ?? mac
            guard let foundVendor = await vendorLookup.lookup(mac: macValue) else { return }
            await MainActor.run {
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

    // MARK: - Bonjour Integration

    func updateDeviceWithBonjourInfo(
        key: String,
        hostname: String,
        ips: Set<String>,
        services: Set<ServiceInfo>,
        modelHint: String? = nil
    ) {
        var targetKey = key
        var existingDevice: Device?

        for ip in ips {
            if let foundKey = findDeviceKeyByIP(ip) {
                targetKey = foundKey
                existingDevice = devices[foundKey]
                loggingCoordinator.log(
                    "🔗 Found existing device by IP \(ip), merging with key: \(targetKey)",
                    level: .debug
                )
                break
            }
        }

        if existingDevice == nil {
            existingDevice = devices[targetKey]
        }

        let now = Date()
        var updatedDevice = existingDevice ?? Device(
            hostname: hostname,
            ips: [],
            services: [],
            firstSeen: now,
            lastSeen: now,
            discoveryMethod: .bonjour
        )
        updatedDevice.hostname = hostname
        updatedDevice.ips.formUnion(ips)
        updatedDevice.services.formUnion(services)
        if let modelHint { updatedDevice.modelHint = modelHint }
        updatedDevice.lastSeen = now

        updateDevice(key: targetKey, device: updatedDevice)

        if existingDevice == nil {
            loggingCoordinator.log("📡 Created Bonjour device: \(targetKey) (\(services.count) services)", level: .info)
        } else {
            loggingCoordinator.log(
                "🔄 Updated Bonjour device: \(targetKey) (+\(services.count) services)",
                level: .debug
            )
        }
    }

    // MARK: - Offline Data Integration

    func mergeOfflineDevices(_ offlineDevices: [String: Device]) {
        var mergedCount = 0

        for (key, offlineDevice) in offlineDevices {
            if let existingDevice = devices[key] {
                var merged = mergeDevice(existing: existingDevice, offline: offlineDevice)
                merged.lastSeen = nil
                updateDevice(key: key, device: merged)
            } else {
                var copy = offlineDevice
                copy.lastSeen = nil
                updateDevice(key: key, device: copy)
            }
            mergedCount += 1
        }

        if mergedCount > 0 {
            loggingCoordinator.log("🔄 Merged \(mergedCount) offline devices", level: .info)
        }
    }

    private func mergeDevice(existing: Device, offline: Device) -> Device {
        var merged = existing
        if let offlineFirst = offline.firstSeen, let existingFirst = existing.firstSeen, offlineFirst < existingFirst {
            merged.firstSeen = offlineFirst
        } else if offline.firstSeen != nil, existing.firstSeen == nil {
            merged.firstSeen = offline.firstSeen
        }
        merged.ips.formUnion(offline.ips)
        merged.services.formUnion(offline.services)
        if merged.mac == nil { merged.mac = offline.mac }
        if merged.vendor == nil { merged.vendor = offline.vendor }
        if merged.deviceType == nil { merged.deviceType = offline.deviceType }
        if merged.modelHint == nil { merged.modelHint = offline.modelHint }
        return merged
    }
}
