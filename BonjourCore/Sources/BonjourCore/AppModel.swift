import Foundation
import Combine

/// AppModel directly coordinates services and publishes state for SwiftUI
@MainActor
public class AppModel: ObservableObject {
    deinit {
        Task { @MainActor [self] in
            self.shutdown()
        }
    }
    private let logLevelDefaultsKey = "logLevelThreshold"
    private let servicePillMaxVisibleKey = "servicePillMaxVisible"
    // Published state
    @Published public var devices: [String: Device] = [:]
    @Published var debugLog: [String] = []
    @Published public var isPaused: Bool = false
    @Published public var logLevel: LoggingService.LogLevel = .info
    @Published public var servicePillMaxVisible: Int = 10

    // Core components
    let logger: LoggingService.Logger
    let loggingCoordinator: LoggingCoordinator
    public let deviceStore: DeviceStore
    let classificationService: DeviceClassificationService
    let kvStore: ICloudKeyValueStore
    let arpService: ARPService
    public let bonjourService: BonjourService
    let snapshotStore: DeviceSnapshotStore.Store
    private let snapshotIO: DeviceSnapshotStore.Store.IO

    private var cancellables = Set<AnyCancellable>()

    public init(loadFromICloud: Bool = true, arpService: ARPService? = nil) {
        // Logging
        if let stored = UserDefaults.standard.value(forKey: logLevelDefaultsKey) as? Int,
           let storedLevel = LoggingService.LogLevel(rawValue: stored) {
            self.logger = LoggingService.Logger(maxSize: 400, threshold: storedLevel)
            self.logLevel = storedLevel
        } else {
            self.logger = LoggingService.Logger(maxSize: 400)
            self.logLevel = .info
        }
        self.loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }

        // temp assign; will clamp after full init
        if let storedMax = UserDefaults.standard.value(forKey: servicePillMaxVisibleKey) as? Int {
            self.servicePillMaxVisible = storedMax
        } else {
            self.servicePillMaxVisible = 10
        }

        // Services
        self.kvStore = ICloudKeyValueStore.shared
        self.arpService = arpService ?? ARPService()
        self.classificationService = DeviceClassificationService(repository: nil)
        self.snapshotStore = DeviceSnapshotStore.Store()
        self.snapshotIO = snapshotStore.makeIOActor()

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

        // Removed legacy snapshot subscription: relying solely on incremental mutation application

        // Start incremental mutation application to build devices map
        Task { [weak self] in
            guard let self = self else { return }
            var incremental: [String: Device] = self.deviceStore.devices
            await MainActor.run { self.devices = incremental }
            for await mutation in self.deviceStore.mutationStream {
                switch mutation {
                case .create(let key, let device), .update(let key, let device):
                    incremental[key] = device
                case .remove(let key):
                    incremental.removeValue(forKey: key)
                case .clear:
                    incremental.removeAll()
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
        // Clamp persisted setting after all properties initialized
        self.servicePillMaxVisible = clampServicePillMax(self.servicePillMaxVisible)
        setupICloudSync()
    }

    // MARK: - Commands

    public func start() { Task { await executeDiscoveryPipeline() } }
    public func refresh() { Task { await performRefresh() } }
    public func saveOffline() { saveOfflineData() }

    // MARK: - UI helpers

    public func togglePauseResume() { isPaused ? resume() : pause() }

    public func setLogLevel(_ level: LoggingService.LogLevel) {
        logLevel = level
        loggingCoordinator.setThreshold(level)
        UserDefaults.standard.set(level.rawValue, forKey: logLevelDefaultsKey)
        loggingCoordinator.log("🔧 Log level set to \(level)", level: .info)
    }

    public func setServicePillMaxVisible(_ value: Int) {
        let clamped = clampServicePillMax(value)
        servicePillMaxVisible = clamped
        UserDefaults.standard.set(clamped, forKey: servicePillMaxVisibleKey)
        loggingCoordinator.log("🔧 Service pill max set to \(clamped)", level: .info)
    }

    private func clampServicePillMax(_ v: Int) -> Int { max(4, min(30, v)) }

    public func saveOfflineData() {
        let currentDevices = deviceStore.devices
        loggingCoordinator.log("💾 Saving \(currentDevices.count) devices to offline storage", level: .info)
        // Save to iCloud KV
        kvStore.saveDevices(currentDevices)
        // Also save to local snapshot as fallback (off-main)
        Task(priority: .utility) { [snapshotIO, loggingCoordinator] in
            do {
                try await snapshotIO.save(devices: currentDevices, metadata: ["savedAt": ISO8601DateFormatter().string(from: Date())])
                loggingCoordinator.log("✅ Saved local snapshot with \(currentDevices.count) devices", level: .info)
            } catch {
                loggingCoordinator.log("⚠️ Failed to save local snapshot: \(error.localizedDescription)", level: .warn)
            }
        }
        loggingCoordinator.log("✅ Successfully saved \(currentDevices.count) devices to offline storage", level: .info)
    }

    public func clearAllData() {
        kvStore.clearDevices()
        deviceStore.clear()
        loggingCoordinator.log("🗑️ All data cleared - KV store and local devices removed", level: .info)
    }

    public func clearKVStore() {
        kvStore.clearDevices()
        loggingCoordinator.log("🗑️ KV store cleared", level: .info)
    }

    public func toggleLogging() {
        Task { await logger.toggleLogging() }
    }

    public func pause() { isPaused = true }
    public func resume() { isPaused = false; start() }

    // MARK: - Discovery Pipeline

    private func executeDiscoveryPipeline() async {
        loggingCoordinator.log("🚀 Starting device discovery pipeline", level: .info)
        await loadOfflineData()
        await performARPScan()
        await startBonjourDiscovery()
        loggingCoordinator.log("✅ Discovery pipeline completed successfully", level: .info)
    }

    private func performRefresh() async {
        loggingCoordinator.log("🔄 Refreshing device status", level: .info)
        await performARPScan()
        await startBonjourDiscovery()
        loggingCoordinator.log("✅ Refresh completed", level: .info)
    }

    private func detectAndSetNetwork() async {
        loggingCoordinator.log("🌐 Detecting current network for KV store", level: .debug)
        do {
            if let primaryIP = try await arpService.getLocalIPAsync(), let network = getNetworkFromIP(primaryIP) {
                kvStore.setNetwork(network)
                loggingCoordinator.log("✅ Network detected and set: \(network)", level: .info)
            } else {
                loggingCoordinator.log("⚠️ Could not detect network, using default", level: .warn)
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

        var loadedFromCloud = false
        if kvStore.isICloudAvailable {
            loggingCoordinator.log("🔍 Checking for offline data in iCloud KV store", level: .debug)
            if let offlineDevices = kvStore.loadDevices() {
                loggingCoordinator.log("📦 Loaded \(offlineDevices.count) devices from iCloud", level: .info)
                deviceStore.mergeOfflineDevices(offlineDevices)
                loadedFromCloud = true
            } else {
                loggingCoordinator.log("ℹ️ No offline data found in iCloud", level: .info)
            }
        } else {
            loggingCoordinator.log("ℹ️ iCloud not available", level: .warn)
        }

        if !loadedFromCloud {
            do {
                if let localDevices = try await snapshotIO.load() {
                    loggingCoordinator.log("📦 Loaded \(localDevices.count) devices from local snapshot", level: .info)
                    deviceStore.mergeOfflineDevices(localDevices)
                } else {
                    loggingCoordinator.log("ℹ️ No local snapshot found", level: .info)
                }
            } catch {
                loggingCoordinator.log("⚠️ Failed to load local snapshot: \(error.localizedDescription)", level: .warn)
            }
        }
    }

    public func performARPScan() async {
        loggingCoordinator.log("🔍 PHASE 2: Performing ARP network scan", level: .info)
        // Fetch ARP table off-main to avoid blocking UI
        // Capture ARP table on main (call not marked nonisolated), then process off-main if heavy
        let arpTable = arpService.getARPTable()
        loggingCoordinator.log("📋 Found \(arpTable.count) devices in ARP table", level: .debug)

        for (ip, mac) in arpTable {
            loggingCoordinator.log("🔍 Processing ARP entry: \(ip) -> \(mac)", level: .trace)
            deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
            loggingCoordinator.log("✅ Processed ARP entry: \(ip)", level: .trace)
        }

        // Start subnet scanning in background (non-blocking). Cancel any existing first.
        activeSubnetScanTask?.cancel()
        activeSubnetScanTask = Task { [weak self] in
            await self?.performSubnetScan()
        }
    }

    private var activeSubnetScanTask: Task<Void, Never>? = nil

    public func cancelSubnetScan() {
        loggingCoordinator.log("🛑 Cancelling subnet scan (requested)", level: .info)
        activeSubnetScanTask?.cancel()
        activeSubnetScanTask = nil
        Task { await arpService.cancelActiveARPProcesses() }
    }

    private func performSubnetScan() async {
        loggingCoordinator.log("🌐 Starting subnet ARP scanning", level: .info)
        do {
            // Async API to avoid blocking main
            // Use async subnet enumeration to avoid blocking the main actor
            guard let localIP = try await arpService.getLocalIPAsync() else { throw BonjourScannerError.networkInterfaceNotFound }
            let subnetIPs = try await arpService.calculateSubnetIPsAsync(from: localIP)
            loggingCoordinator.log("📡 (Async) Scanning \(subnetIPs.count) IPs in subnet", level: .debug)

            let batchSize = 10
            let maxBatches = 5

            for (batchIndex, batch) in subnetIPs.chunked(into: batchSize).enumerated() {
                if Task.isCancelled {
                    loggingCoordinator.log("🛑 Subnet scan cancelled before batch \(batchIndex)", level: .info)
                    break
                }
                if batchIndex >= maxBatches {
                    loggingCoordinator.log("⏹️ Subnet scan limited to \(maxBatches * batchSize) IPs", level: .info)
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
                    loggingCoordinator.log("🛑 Subnet scan cancelled after batch \(batchIndex)", level: .info)
                    break
                }
            }

            if Task.isCancelled {
                loggingCoordinator.log("⏹️ Subnet scan terminated early (cancelled)", level: .info)
            } else {
                loggingCoordinator.log("✅ Subnet scan completed", level: .info)
            }
        } catch {
            loggingCoordinator.log("⚠️ Subnet scan failed: \(error.localizedDescription)", level: .warn)
        }
    }

    private func startBonjourDiscovery() async {
        loggingCoordinator.log("📡 PHASE 3: Starting Bonjour discovery", level: .info)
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
        loggingCoordinator.log("☁️ iCloud data changed, syncing...", level: .debug)
        loggingCoordinator.log("ℹ️ Skipping iCloud sync to prevent repeated KV loads", level: .debug)
    }

    // MARK: - Helpers

    public func shutdown() {
        cancelSubnetScan()
        bonjourService.stopDiscovery()
        loggingCoordinator.log("🛑 AppModel shutdown invoked", level: .info)
    }

    private func getNetworkFromIP(_ ip: String) -> String? {
        let components = ip.split(separator: ".")
        if components.count >= 3 { return "\(components[0]).\(components[1]).\(components[2])" }
        return nil
    }
}

#if DEBUG
extension AppModel {
    func __test_shutdown() {
        shutdown()
    }
}
#endif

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
