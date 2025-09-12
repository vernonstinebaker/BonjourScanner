//
//  NetworkScanner.swift
//  BonjourScanner
//
//  Handles network scanning operations including ARP table reading and subnet scanning
//

import Foundation

class NetworkScanner {
    private let deviceStore: DeviceStore
    private let arpService: ARPService
    private let loggingCoordinator: LoggingCoordinator
    private let networkQueue: DispatchQueue
    private let processingQueue: DispatchQueue

    init(deviceStore: DeviceStore,
         arpService: ARPService,
         loggingCoordinator: LoggingCoordinator,
         networkQueue: DispatchQueue,
         processingQueue: DispatchQueue) {
        self.deviceStore = deviceStore
        self.arpService = arpService
        self.loggingCoordinator = loggingCoordinator
        self.networkQueue = networkQueue
        self.processingQueue = processingQueue
    }

    /// Starts ARP scanning to quickly populate device stubs
    func startARPScan() {
        Task { @MainActor in
            // PHASE 1: Read existing ARP table (very fast)
            loggingCoordinator.log("⚡ Starting ARP scan: Reading existing ARP table")
            readARPTableForExistingDevices()

            // PHASE 2: Scan local subnet for new devices
            networkQueue.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                Task { @MainActor in
                    self?.loggingCoordinator.log("🔍 Starting ARP scan: Scanning local subnet")
                    self?.scanLocalSubnet()
                }
            }
        }
    }

    // MARK: - ARP Table Reading (Fast)
    private func readARPTableForExistingDevices() {
        let arpTable = arpService.getARPTable()
        // Move ALL ARP processing to background queue to prevent UI blocking
        processingQueue.async { [weak self] in
            guard let self else { return }

            Task {
                var localUpdatedCount = 0

                for (ipString, macString) in arpTable {
                    // Update device with ARP information (handles MAC and vendor lookup internally)
                    await self.deviceStore.updateDeviceWithARPInfo(ip: ipString, mac: macString)
                    localUpdatedCount += 1
                }

                // Update UI and log results on main thread
                await MainActor.run {
                    if localUpdatedCount > 0 {
                        self.loggingCoordinator.log("✅ ARP table scan: updated \(localUpdatedCount) devices with MAC addresses")
                    } else if !arpTable.isEmpty {
                        self.loggingCoordinator.log("ℹ️ ARP table scan: \(arpTable.count) entries found, no new MAC updates needed")
                    }
                }
            }
        }
    }

    // MARK: - ARP Subnet Scanning
    private func scanLocalSubnet() {
        do {
            let subnetIPs = try arpService.scanLocalSubnet()
            loggingCoordinator.log("ARP scanning subnet with \(subnetIPs.count) IPs")

            // Process IPs in batches to avoid overwhelming the system
            let batchSize = 10
            for batchStart in stride(from: 0, to: subnetIPs.count, by: batchSize) {
                let batchEnd = min(batchStart + batchSize, subnetIPs.count)
                let batch = Array(subnetIPs[batchStart..<batchEnd])

                DispatchQueue.global().asyncAfter(deadline: .now() + Double(batchStart / batchSize) * 0.1) { [weak self] in
                    guard let self = self else { return }
                    Task {
                        for ip in batch {
                            await self.pingAndDiscoverDevice(at: ip)
                        }
                    }
                }
            }
        } catch {
            loggingCoordinator.log("ARP subnet scanning failed: \(error.localizedDescription)")
        }
    }

    private func pingAndDiscoverDevice(at ip: String) async {
        // Reduced logging - only log successful discoveries or significant errors
        let hostname = "Unknown-\(ip)"

        // Try to discover device via network scanner
        do {
            let discovery = try arpService.discoverDevice(at: ip)

            do {
                // Update device with ARP discovery information
                if let mac = discovery.mac {
                    await self.deviceStore.updateDeviceWithARPInfo(ip: ip, mac: mac)
                    loggingCoordinator.log("🆕 ARP: Discovered device at '\(ip)' - MAC: \(mac)")
                }
            } catch {
                // Only log classification failures, not ARP failures
                loggingCoordinator.log("⚠️ Classification failed for '\(hostname)': \(error.localizedDescription)")
            }
        } catch {
            // Significantly reduced logging for ARP failures - only log if it's not the expected case
            let errorDesc = error.localizedDescription
            if !errorDesc.contains("Failed to resolve ARP") && !errorDesc.contains("Device may be offline") {
                loggingCoordinator.log("⚠️ ARP discovery error for \(ip): \(errorDesc)")
            }
        }
    }
}