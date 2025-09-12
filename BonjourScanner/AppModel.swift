// filepath: BonjourScanner/AppModel.swift
import Foundation
import Combine

/// Phase 2: AppModel now directly coordinates services (replaces ServiceOrchestrator)
@MainActor
class AppModel: ObservableObject {
    // Publicly published state for SwiftUI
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

    private var cancellables = Set<AnyCancellable>()

    init(loadFromICloud: Bool = true) {
        // Initialize services
        self.logger = LoggingService.Logger(maxSize: 400)
        self.kvStore = ICloudKeyValueStore.shared
        self.arpService = ARPService()

        // Logging
        self.loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }

        // Classification
        self.classificationService = DeviceClassificationService(repository: nil)

        // Store
        self.deviceStore = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classificationService, loadFromICloud: loadFromICloud)
        self.classificationService.updateDeviceStore(deviceStore)

        // Bonjour
        self.bonjourService = BonjourService(
            logger: logger,
            arpService: arpService,
            loggingCoordinator: loggingCoordinator
        )

        // Cross-wire dependencies
        bonjourService.setDeviceStore(deviceStore)

        // Pipe logs to @Published debugLog
        loggingCoordinator.updateDebugLogHandler { [weak self] logs in
            self?.debugLog = logs
        }

        // Publish device snapshots for SwiftUI
        deviceStore.$devices
            .sink { [weak self] snapshot in
                self?.devices = snapshot
            }
            .store(in: &cancellables)

        // iCloud change notifications (throttled/no-op for now)
        setupICloudSync()
    }

    // MARK: - Commands

    func start() {
        Task { await executeDiscoveryPipeline() }
    }

    func refresh() {
        Task { await performRefresh() }
    }

    func saveOffline() {
        saveOfflineData()
    }

    // MARK: - UI parity helpers
    func togglePauseResume() {
        if isPaused { resume() } else { pause() }
    }

    func saveOfflineData() { // compatibility alias + implementation
        let currentDevices = deviceStore.devices
        loggingCoordinator.log("💾 Saving \(currentDevices.count) devices to offline storage")
        kvStore.saveDevices(currentDevices)
        loggingCoordinator.log("✅ Successfully saved \(currentDevices.count) devices to offline storage")
    }

    func clearAllData() {
        kvStore.clearDevices()
        deviceStore.clear()
        loggingCoordinator.log("🗑️ All data cleared - KV store and local devices removed")
    }

    func pause() { isPaused = true }

    func resume() {
        isPaused = false
        start()
    }

    // MARK: - Discovery Pipeline (moved from ServiceOrchestrator)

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

        guard kvStore.isICloudAvailable else {
            loggingCoordinator.log("ℹ️ iCloud not available, skipping offline data load")
            return
        }

        loggingCoordinator.log("🔍 Checking for offline data in iCloud KV store")
        if let offlineDevices = kvStore.loadDevices() {
            loggingCoordinator.log("📦 Loaded \(offlineDevices.count) devices from iCloud")
            deviceStore.mergeOfflineDevices(offlineDevices)
        } else {
            loggingCoordinator.log("ℹ️ No offline data found in iCloud")
        }
    }

    private func performARPScan() async {
        loggingCoordinator.log("🔍 PHASE 2: Performing ARP network scan")
        let arpTable = arpService.getARPTable()
        loggingCoordinator.log("📋 Found \(arpTable.count) devices in ARP table")

        for (ip, mac) in arpTable {
            loggingCoordinator.log("🔍 Processing ARP entry: \(ip) -> \(mac)")
            deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
            loggingCoordinator.log("✅ Processed ARP entry: \(ip)")
        }

        // Start subnet scanning in background (non-blocking)
        Task { await performSubnetScan() }
    }

    private func performSubnetScan() async {
        loggingCoordinator.log("🌐 Starting subnet ARP scanning")
        do {
            let subnetIPs = try arpService.scanLocalSubnet()
            loggingCoordinator.log("📡 Scanning \(subnetIPs.count) IPs in subnet")

            let batchSize = 10
            let maxBatches = 5

            for (batchIndex, batch) in subnetIPs.chunked(into: batchSize).enumerated() {
                if batchIndex >= maxBatches { loggingCoordinator.log("⏹️ Subnet scan limited to \(maxBatches * batchSize) IPs"); break }

                await withTaskGroup(of: Void.self) { group in
                    for ip in batch {
                        group.addTask {
                            do {
                                let result = try await self.arpService.discoverDevice(at: ip)
                                if let mac = result.mac {
                                    await MainActor.run {
                                        self.deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
                                    }
                                }
                            } catch { /* ignore individual failures */ }
                        }
                    }
                    await group.waitForAll()
                }

                try await Task.sleep(nanoseconds: 100_000_000)
            }

            loggingCoordinator.log("✅ Subnet scan completed")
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
