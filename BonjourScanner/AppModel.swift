import Foundation
import Combine

/// AppModel directly coordinates services and publishes state for SwiftUI
@MainActor
class AppModel: ObservableObject {
    // Published state
    @Published var devices: [String: Device] = [:]
    @Published var debugLog: [String] = []
    @Published var isPaused: Bool = false

    // Core components
    let logger: LoggingService.Logger
    let loggingCoordinator: LoggingCoordinator
    let deviceStore: DeviceStore
    let classificationService: DeviceClassificationService
    let kvStore: ICloudKeyValueStore
    let arpService: ARPService
    let bonjourService: BonjourService
    let snapshotStore: DeviceSnapshotStore.Store

    private var cancellables = Set<AnyCancellable>()

    init(loadFromICloud: Bool = true, arpService: ARPService? = nil) {
        // Logging
        self.logger = LoggingService.Logger(maxSize: 400)
        self.loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }

        // Services
        self.kvStore = ICloudKeyValueStore.shared
        self.arpService = arpService ?? ARPService()
        self.classificationService = DeviceClassificationService(repository: nil)
        self.snapshotStore = DeviceSnapshotStore.Store()

        // Store
        self.deviceStore = DeviceStore(
            loggingCoordinator: loggingCoordinator,
            classificationService: classificationService,
            loadFromICloud: loadFromICloud
        )
        self.classificationService.updateDeviceStore(deviceStore)

        // Sync devices from deviceStore (single subscription)
        // Removed duplicate subscription further below

        // Bonjour
        self.bonjourService = BonjourService(
            logger: logger,
            loggingCoordinator: loggingCoordinator,
            browser: BonjourBrowser()
        )
        bonjourService.setDeviceStore(deviceStore)

        // Pipe logs to @Published debugLog
        loggingCoordinator.updateDebugLogHandler { [weak self] logs in
            self?.debugLog = logs
        }

        // Legacy snapshot subscription (will be removed after mutation-driven path validated)
        deviceStore.$devices
            .receive(on: DispatchQueue.main)
            .sink { [weak self] snapshot in self?.devices = snapshot }
            .store(in: &cancellables)

        // Start incremental mutation application to build devices map
        Task { [weak self] in
            guard let self = self else { return }
            var incremental: [String: Device] = self.devices
            for await mutation in self.deviceStore.mutationStream {
                switch mutation {
                case .create(let key, let device), .update(let key, let device):
                    incremental[key] = device
                case .remove(let key):
                    incremental.removeValue(forKey: key)
                case .clear:
                    incremental.removeAll()
                case .vendorEnriched(let key, let vendor):
                    if var d = incremental[key], d.vendor == nil { d.vendor = vendor; incremental[key] = d }
                case .classificationUpdated(let key, let type, let confidence, let reason):
                    if var d = incremental[key] {
                        d.deviceType = type
                        d.deviceTypeConfidence = confidence
                        d.classificationReason = reason
                        incremental[key] = d
                    }
                }
                await MainActor.run { [incremental] in
                    self.devices = incremental
                }
            }
        }

        // iCloud change notifications (throttled/no-op for now)
        setupICloudSync()
    }

    // MARK: - Commands

    func start() { Task { await executeDiscoveryPipeline() } }
    func refresh() { Task { await performRefresh() } }
    func saveOffline() { saveOfflineData() }

    // MARK: - UI helpers

    func togglePauseResume() { isPaused ? resume() : pause() }

    func saveOfflineData() {
        let currentDevices = deviceStore.devices
        loggingCoordinator.log("💾 Saving \(currentDevices.count) devices to offline storage")
        // Save to iCloud KV
        kvStore.saveDevices(currentDevices)
        // Also save to local snapshot as fallback (off-main)
        Task.detached(priority: .utility) { [snapshotStore, loggingCoordinator] in
            do {
                try await snapshotStore.saveAsync(devices: currentDevices, metadata: ["savedAt": ISO8601DateFormatter().string(from: Date())])
                await MainActor.run { loggingCoordinator.log("✅ Saved local snapshot with \(currentDevices.count) devices") }
            } catch {
                await MainActor.run { loggingCoordinator.log("⚠️ Failed to save local snapshot: \(error.localizedDescription)") }
            }
        }
        loggingCoordinator.log("✅ Successfully saved \(currentDevices.count) devices to offline storage")
    }

    func clearAllData() {
        kvStore.clearDevices()
        deviceStore.clear()
        loggingCoordinator.log("🗑️ All data cleared - KV store and local devices removed")
    }

    func toggleLogging() {
        Task { await logger.toggleLogging() }
    }

    func pause() { isPaused = true }
    func resume() { isPaused = false; start() }

    // MARK: - Discovery Pipeline

    private func executeDiscoveryPipeline() async {
        loggingCoordinator.log("🚀 Starting device discovery pipeline")
        await loadOfflineData()
        await performARPScan()
        await startBonjourDiscovery()
        loggingCoordinator.log("✅ Discovery pipeline completed successfully")
    }

    private func performRefresh() async {
        loggingCoordinator.log("🔄 Refreshing device status")
        await performARPScan()
        await startBonjourDiscovery()
        loggingCoordinator.log("✅ Refresh completed")
    }

    private func detectAndSetNetwork() async {
        loggingCoordinator.log("🌐 Detecting current network for KV store")
        do {
            if let primaryIP = try arpService.getLocalIP(), let network = getNetworkFromIP(primaryIP) {
                kvStore.setNetwork(network)
                loggingCoordinator.log("✅ Network detected and set: \(network)")
            } else {
                loggingCoordinator.log("⚠️ Could not detect network, using default")
                kvStore.setNetwork("unknown")
            }
        } catch {
            loggingCoordinator.log("⚠️ Network detection failed: \(error.localizedDescription)")
            kvStore.setNetwork("unknown")
        }
    }

    private func loadOfflineData() async {
        loggingCoordinator.log("📥 PHASE 1: Loading offline device data")
        await detectAndSetNetwork()

        var loadedFromCloud = false
        if kvStore.isICloudAvailable {
            loggingCoordinator.log("🔍 Checking for offline data in iCloud KV store")
            if let offlineDevices = kvStore.loadDevices() {
                loggingCoordinator.log("📦 Loaded \(offlineDevices.count) devices from iCloud")
                deviceStore.mergeOfflineDevices(offlineDevices)
                loadedFromCloud = true
            } else {
                loggingCoordinator.log("ℹ️ No offline data found in iCloud")
            }
        } else {
            loggingCoordinator.log("ℹ️ iCloud not available")
        }

        if !loadedFromCloud {
            do {
                if let localDevices = try await snapshotStore.loadAsync() {
                    loggingCoordinator.log("📦 Loaded \(localDevices.count) devices from local snapshot")
                    deviceStore.mergeOfflineDevices(localDevices)
                } else {
                    loggingCoordinator.log("ℹ️ No local snapshot found")
                }
            } catch {
                loggingCoordinator.log("⚠️ Failed to load local snapshot: \(error.localizedDescription)")
            }
        }
    }

    func performARPScan() async {
        loggingCoordinator.log("🔍 PHASE 2: Performing ARP network scan")
        let arpTable = arpService.getARPTable()
        loggingCoordinator.log("📋 Found \(arpTable.count) devices in ARP table")

        for (ip, mac) in arpTable {
            loggingCoordinator.log("🔍 Processing ARP entry: \(ip) -> \(mac)")
            deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
            loggingCoordinator.log("✅ Processed ARP entry: \(ip)")
        }

        // Start subnet scanning in background (non-blocking). Cancel any existing first.
        activeSubnetScanTask?.cancel()
        activeSubnetScanTask = Task { [weak self] in
            await self?.performSubnetScan()
        }
    }

    private var activeSubnetScanTask: Task<Void, Never>? = nil

    func cancelSubnetScan() {
        loggingCoordinator.log("🛑 Cancelling subnet scan (requested)")
        activeSubnetScanTask?.cancel()
        activeSubnetScanTask = nil
        Task { await arpService.cancelActiveARPProcesses() }
    }

    private func performSubnetScan() async {
        loggingCoordinator.log("🌐 Starting subnet ARP scanning")
        do {
            // Async API to avoid blocking main
            let subnetIPs = try await arpService.scanLocalSubnetAsync()
            loggingCoordinator.log("📡 Scanning \(subnetIPs.count) IPs in subnet")

            let batchSize = 10
            let maxBatches = 5

            for (batchIndex, batch) in subnetIPs.chunked(into: batchSize).enumerated() {
                if Task.isCancelled {
                    loggingCoordinator.log("🛑 Subnet scan cancelled before batch \(batchIndex)")
                    break
                }
                if batchIndex >= maxBatches {
                    loggingCoordinator.log("⏹️ Subnet scan limited to \(maxBatches * batchSize) IPs")
                    break
                }

                await withTaskGroup(of: Void.self) { group in
                    for ip in batch {
                        group.addTask { [arpService, deviceStore, loggingCoordinator] in
                            if Task.isCancelled { return }
                            do {
                                let result = try await arpService.discoverDevice(at: ip)
                                if Task.isCancelled { return }
                                if let mac = result.mac {
                                    await MainActor.run {
                                        deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
                                    }
                                }
                            } catch {
                                _ = loggingCoordinator // swallow per-IP errors
                            }
                        }
                    }
                    await group.waitForAll()
                }

                // Short delay between batches; cancel responsive
                try await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled {
                    loggingCoordinator.log("🛑 Subnet scan cancelled after batch \(batchIndex)")
                    break
                }
            }

            if Task.isCancelled {
                loggingCoordinator.log("⏹️ Subnet scan terminated early (cancelled)")
            } else {
                loggingCoordinator.log("✅ Subnet scan completed")
            }
        } catch {
            loggingCoordinator.log("⚠️ Subnet scan failed: \(error.localizedDescription)")
        }
    }

    private func startBonjourDiscovery() async {
        loggingCoordinator.log("📡 PHASE 3: Starting Bonjour discovery")
        bonjourService.startDiscovery()
    }

    // MARK: - iCloud Synchronization

    private func setupICloudSync() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self = self else { return }
            NotificationCenter.default.publisher(for: .iCloudDevicesDidChange)
                .sink { [weak self] _ in
                    Task { [weak self] in
                        await self?.handleICloudSync()
                    }
                }
                .store(in: &self.cancellables)
        }
    }

    private func handleICloudSync() async {
        loggingCoordinator.log("☁️ iCloud data changed, syncing...")
        loggingCoordinator.log("ℹ️ Skipping iCloud sync to prevent repeated KV loads")
    }

    // MARK: - Helpers

    private func getNetworkFromIP(_ ip: String) -> String? {
        let components = ip.split(separator: ".")
        if components.count >= 3 { return "\(components[0]).\(components[1]).\(components[2])" }
        return nil
    }
}

private extension Array {
    func chunked(into size: Int) -> [[Element]] {
        guard size > 0 else { return [Array(self)] }
        var result: [[Element]] = []
        result.reserveCapacity((count + size - 1) / size)
        var idx = 0
        while idx < count {
            let end = Swift.min(idx + size, count)
            result.append(Array(self[idx..<end]))
            idx = end
        }
        return result
    }
}
