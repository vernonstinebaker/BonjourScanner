import Foundation

@MainActor
public extension AppModel {
    // MARK: - Synthetic Fixtures

    func loadSyntheticFixtures(_ sampleDevices: [String: Device], sampleLogs: [String] = []) {
        isDemoMode = true
        cancelSubnetScan()
        bonjourService.stopDiscovery()
        deviceStore.clear()
        for (key, device) in sampleDevices.sorted(by: { $0.key < $1.key }) {
            deviceStore.updateDevice(key: key, device: device, classify: false)
        }
        devices = sampleDevices
        lastSyncDate = Date()
        if !sampleLogs.isEmpty {
            loggingCoordinator.setDebugLogs(sampleLogs)
        }
    }

    func enableEmptyDemoMode() {
        isDemoMode = true
        cancelSubnetScan()
        bonjourService.stopDiscovery()
        deviceStore.clear()
        devices = [:]
        loggingCoordinator.setDebugLogs([
            "[INFO] Started in empty demo mode — no live network scan performed"
        ])
    }

    // MARK: - Persistence

    func saveOfflineData() {
        let currentDevices = deviceStore.devices
        loggingCoordinator.log("💾 Saving \(currentDevices.count) devices to offline storage", level: .info)
        kvStore.saveDevices(currentDevices)
        lastSyncDate = kvStore.lastSyncDate ?? Date()
        Task(priority: .utility) { [snapshotIO, loggingCoordinator] in
            do {
                try await snapshotIO.save(
                    devices: currentDevices,
                    metadata: ["savedAt": ISO8601DateFormatter().string(from: Date())]
                )
                loggingCoordinator.log("✅ Saved local snapshot with \(currentDevices.count) devices", level: .info)
            } catch {
                loggingCoordinator.log("⚠️ Failed to save local snapshot: \(error.localizedDescription)", level: .warn)
            }
        }
    }

    // MARK: - Discovery Pipeline

    func executeDiscoveryPipeline() async {
        loggingCoordinator.log("🚀 Starting device discovery pipeline", level: .info)
        await loadOfflineData()
        await performARPScan()
        startBonjourDiscovery()
        loggingCoordinator.log("✅ Discovery pipeline completed successfully", level: .info)
    }

    func performRefresh() async {
        loggingCoordinator.log("🔄 Refreshing device status", level: .info)
        await performARPScan()
        startBonjourDiscovery()
        loggingCoordinator.log("✅ Refresh completed", level: .info)
    }

    func performARPScan() async {
        loggingCoordinator.log("🔍 PHASE 2: Performing ARP network scan", level: .info)
        let arpTable = arpService.getARPTable()
        loggingCoordinator.log("📋 Found \(arpTable.count) devices in ARP table", level: .debug)

        for (ip, mac) in arpTable {
            loggingCoordinator.log("🔍 Processing ARP entry: \(ip) -> \(mac)", level: .trace)
            deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
        }

        activeSubnetScanTask?.cancel()
        activeSubnetScanTask = Task { [weak self] in
            await self?.performSubnetScan()
        }
    }

    func cancelSubnetScan() {
        loggingCoordinator.log("🛑 Cancelling subnet scan (requested)", level: .info)
        activeSubnetScanTask?.cancel()
        activeSubnetScanTask = nil
        Task { await arpService.cancelActiveARPProcesses() }
    }

    func setupICloudSync() {
        iCloudNotificationTask?.cancel()
        iCloudNotificationTask = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .iCloudDevicesDidChange) {
                guard let self, !Task.isCancelled else { break }
                lastSyncDate = kvStore.lastSyncDate
                loggingCoordinator.log("☁️ iCloud data changed, metadata refreshed", level: .debug)
            }
        }
    }

    // MARK: - Private Pipeline Helpers

    private func detectAndSetNetwork() async {
        loggingCoordinator.log("🌐 Detecting current network for KV store", level: .debug)
        do {
            if let primaryIP = try await arpService.getLocalIPAsync(), let network = networkPrefix(from: primaryIP) {
                kvStore.setNetwork(network)
                loggingCoordinator.log("✅ Network detected and set: \(network)", level: .info)
            } else {
                kvStore.setNetwork("unknown")
            }
        } catch {
            loggingCoordinator.log("⚠️ Network detection failed: \(error.localizedDescription)", level: .warn)
            kvStore.setNetwork("unknown")
        }
    }

    private func loadOfflineData() async {
        loggingCoordinator.log("📥 PHASE 1: Loading offline device data", level: .info)
        await detectAndSetNetwork()

        if kvStore.isICloudAvailable, let offlineDevices = kvStore.loadDevices() {
            loggingCoordinator.log("📦 Loaded \(offlineDevices.count) devices from iCloud", level: .info)
            deviceStore.mergeOfflineDevices(offlineDevices)
            lastSyncDate = kvStore.lastSyncDate
            return
        }

        do {
            if let localDevices = try await snapshotIO.load() {
                loggingCoordinator.log("📦 Loaded \(localDevices.count) devices from local snapshot", level: .info)
                deviceStore.mergeOfflineDevices(localDevices)
            }
        } catch {
            loggingCoordinator.log("⚠️ Failed to load local snapshot: \(error.localizedDescription)", level: .warn)
        }
    }

    private func performSubnetScan() async {
        loggingCoordinator.log("🌐 Starting subnet ARP scanning", level: .info)
        do {
            guard let localIP = try await arpService.getLocalIPAsync() else {
                throw BonjourScannerError.networkInterfaceNotFound
            }
            let subnetIPs = try await arpService.calculateSubnetIPsAsync(from: localIP)
            loggingCoordinator.log("📡 (Async) Scanning \(subnetIPs.count) IPs in subnet", level: .debug)

            let batches = subnetIPs.chunked(into: 10).prefix(5)
            for (batchIndex, batch) in batches.enumerated() {
                guard !Task.isCancelled else { break }
                await scanBatch(batch)
                try await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled {
                    loggingCoordinator.log("🛑 Subnet scan cancelled after batch \(batchIndex)", level: .info)
                    break
                }
            }
            let status = Task.isCancelled ? "terminated early (cancelled)" : "completed"
            loggingCoordinator.log("✅ Subnet scan \(status)", level: .info)
        } catch {
            loggingCoordinator.log("⚠️ Subnet scan failed: \(error.localizedDescription)", level: .warn)
        }
    }

    private func scanBatch(_ batch: [String]) async {
        await withTaskGroup(of: Void.self) { group in
            for ip in batch {
                group.addTask { [arpService, deviceStore] in
                    guard
                        !Task.isCancelled, let result = try? await arpService.discoverDevice(at: ip),
                        !Task.isCancelled else { return }
                    if let mac = result.mac {
                        await MainActor.run { deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac) }
                    }
                }
            }
            await group.waitForAll()
        }
    }

    private func startBonjourDiscovery() {
        loggingCoordinator.log("📡 PHASE 3: Starting Bonjour discovery", level: .info)
        bonjourService.startDiscovery()
    }

    private func networkPrefix(from ip: String) -> String? {
        let components = ip.split(separator: ".")
        guard components.count >= 3 else { return nil }
        return "\(components[0]).\(components[1]).\(components[2])"
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [self] }
        var result: [[Element]] = []
        result.reserveCapacity((count + size - 1) / size)
        var idx = 0
        while idx < count {
            let end = Swift.min(idx + size, count)
            result.append(Array(self[idx ..< end]))
            idx = end
        }
        return result
    }
}
