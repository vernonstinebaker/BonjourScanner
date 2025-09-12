#if LEGACY_COORDINATORS
import Foundation
import Combine

/// Coordinates the device discovery pipeline: KV Load → ARP Scan → Bonjour Discovery
class ServiceOrchestrator {
    private var deviceStore: DeviceStore!
    private let kvStore: ICloudKeyValueStore
    private let arpService: ARPService
    private let bonjourService: BonjourService
    private let loggingCoordinator: LoggingCoordinator

    private var cancellables = Set<AnyCancellable>()

    init(kvStore: ICloudKeyValueStore,
          arpService: ARPService,
          bonjourService: BonjourService,
          loggingCoordinator: LoggingCoordinator) {
        self.kvStore = kvStore
        self.arpService = arpService
        self.bonjourService = bonjourService
        self.loggingCoordinator = loggingCoordinator

        setupICloudSync()
    }

    /// Set the device store after initialization
    func setDeviceStore(_ deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
    }

    // MARK: - Pipeline Execution

    /// Executes the complete discovery pipeline (called once at startup)
    func executeDiscoveryPipeline() async {
        loggingCoordinator.log("🚀 Starting device discovery pipeline")

        // PHASE 1: Load offline data from iCloud (only once at startup)
        await loadOfflineData()

        // PHASE 2: ARP scanning for existing devices
        await performARPScan()

        // PHASE 3: Bonjour discovery (runs continuously in background)
        await startBonjourDiscovery()

        loggingCoordinator.log("✅ Discovery pipeline completed successfully")
    }

    /// Performs refresh operation (re-scan ARP + ping, don't reload offline data)
    func performRefresh() async {
        loggingCoordinator.log("🔄 Refreshing device status")

        // PHASE 1: Re-scan ARP table and ping to update online status
        await performARPScan()

        // PHASE 2: Ensure Bonjour is still running
        await startBonjourDiscovery()

        loggingCoordinator.log("✅ Refresh completed")
    }

    /// Detects the current network and sets it in the KV store for proper key lookup
    private func detectAndSetNetwork() async {
        loggingCoordinator.log("🌐 Detecting current network for KV store")

        do {
            let arpService = ARPService()
            if let primaryIP = try arpService.getLocalIP(),
               let network = getNetworkFromIP(primaryIP) {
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

    /// Loads offline device data from iCloud Key-Value store
    private func loadOfflineData() async {
        loggingCoordinator.log("📥 PHASE 1: Loading offline device data")

        // First, detect and set the current network for proper KV store key lookup
        await detectAndSetNetwork()

        guard kvStore.isICloudAvailable else {
            loggingCoordinator.log("ℹ️ iCloud not available, skipping offline data load")
            return
        }

        loggingCoordinator.log("🔍 Checking for offline data in iCloud KV store")
        if let offlineDevices = kvStore.loadDevices() {
            loggingCoordinator.log("📦 Loaded \(offlineDevices.count) devices from iCloud")

            // Merge offline devices with current store
            deviceStore.mergeOfflineDevices(offlineDevices)
        } else {
            loggingCoordinator.log("ℹ️ No offline data found in iCloud")
        }
    }

    /// Performs ARP scanning to populate device store with network devices
    private func performARPScan() async {
        loggingCoordinator.log("🔍 PHASE 2: Performing ARP network scan")

        // Get ARP table and update device store
        let arpTable = arpService.getARPTable()
        loggingCoordinator.log("📋 Found \(arpTable.count) devices in ARP table")

        // Update device store with ARP information sequentially for debugging
        for (ip, mac) in arpTable {
            loggingCoordinator.log("🔍 Processing ARP entry: \(ip) -> \(mac)")
            deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
            loggingCoordinator.log("✅ Processed ARP entry: \(ip)")
        }

        // Start subnet scanning in background (non-blocking)
        Task {
            await performSubnetScan()
        }
    }

    /// Performs subnet scanning to discover additional devices
    private func performSubnetScan() async {
        loggingCoordinator.log("🌐 Starting subnet ARP scanning")

        do {
            let subnetIPs = try arpService.scanLocalSubnet()
            loggingCoordinator.log("📡 Scanning \(subnetIPs.count) IPs in subnet")

            // Process subnet IPs in batches to avoid overwhelming the network
            let batchSize = 10
            let maxBatches = 5 // Limit to prevent long-running scans

            for (batchIndex, batch) in subnetIPs.chunkedLocal(into: batchSize).enumerated() {
                // Stop after maxBatches to prevent indefinite scanning
                if batchIndex >= maxBatches {
                    loggingCoordinator.log("⏹️ Subnet scan limited to \(maxBatches * batchSize) IPs")
                    break
                }

                await withTaskGroup(of: Void.self) { group in
                    for ip in batch {
                        group.addTask {
                            do {
                                let result = try await self.arpService.discoverDevice(at: ip)
                                if let mac = result.mac {
                                    await self.deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
                                }
                            } catch {
                                // Silently ignore individual IP scan failures
                            }
                        }
                    }
                    await group.waitForAll()
                }

                // Small delay between batches to be network-friendly
                try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds
            }

            loggingCoordinator.log("✅ Subnet scan completed")

        } catch {
            loggingCoordinator.log("⚠️ Subnet scan failed: \(error.localizedDescription)")
        }
    }

    /// Starts Bonjour discovery service
    private func startBonjourDiscovery() async {
        loggingCoordinator.log("📡 PHASE 3: Starting Bonjour discovery")

        // Bonjour service will run continuously and update the device store
        bonjourService.startDiscovery()
    }

    // MARK: - iCloud Synchronization

    /// Sets up iCloud synchronization for device data
    private func setupICloudSync() {
        // Listen for iCloud changes from other devices
        // Add a small delay to avoid triggering during initial setup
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

    /// Handles iCloud synchronization when data changes externally
    private func handleICloudSync() async {
        loggingCoordinator.log("☁️ iCloud data changed, syncing...")

        // For now, just skip iCloud sync to avoid repeated KV loads
        // This can be re-enabled later with proper throttling
        loggingCoordinator.log("ℹ️ Skipping iCloud sync to prevent repeated KV loads")
    }

    // MARK: - Manual Operations

    /// Manually refreshes the discovery pipeline
    func refresh() async {
        loggingCoordinator.log("🔄 Manual refresh requested")

        // Stop current operations
        bonjourService.stopDiscovery()

        // Clear device store
        deviceStore.clear()

        // Restart pipeline
        await executeDiscoveryPipeline()
    }

    /// Saves current device data to offline storage
    func saveOfflineData() {
        let currentDevices = deviceStore.devices
        loggingCoordinator.log("💾 Saving \(currentDevices.count) devices to offline storage")
        print("DEBUG: ServiceOrchestrator.saveOfflineData() - Saving \(currentDevices.count) devices")

        kvStore.saveDevices(currentDevices)
        loggingCoordinator.log("✅ Successfully saved \(currentDevices.count) devices to offline storage")
    }

    /// Gets the current status of Bonjour discovery
    func getBonjourStatus() -> String {
        return bonjourService.getDiscoveryStatus()
    }
}

// MARK: - Helper Extensions

extension Array {
    func chunkedLocal(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self[$0..<Swift.min($0 + size, count)])
        }
    }
}

// MARK: - Network Helpers

extension ServiceOrchestrator {
    private func getNetworkFromIP(_ ip: String) -> String? {
        let components = ip.split(separator: ".")
        if components.count >= 3 {
            return "\(components[0]).\(components[1]).\(components[2])"
        }
        return nil
    }
}
#endif
