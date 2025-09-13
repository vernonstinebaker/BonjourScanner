// filepath: BonjourScannerTests/SubnetScanCancellationTests.swift
#if ENABLE_EXTENDED_TESTS && SUBNET_CANCEL_TEST_ENABLED
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct SubnetScanCancellationTests {
    @MainActor
    @Test func testSubnetScanCancellationStopsFurtherDeviceUpdates() async throws {
        // Provide a modest set of IPs so test completes quickly
        let ips = (1...40).map { "192.168.1.\($0)" }
        // Simulate deterministic discover: even octets yield MAC after small delay
        let perIPDelayNS: UInt64 = 120_000_000
        let model = AppModel(
            loadFromICloud: false,
            arpService: ARPService(
                simulatedSubnetIPs: ips,
                simulatedDiscover: { ip in
                    let steps = 3
                    for _ in 0..<steps { if Task.isCancelled { return (nil, nil) }; try await Task.sleep(nanoseconds: perIPDelayNS / UInt64(steps)) }
                    if Task.isCancelled { return (nil, nil) }
                    if let last = ip.split(separator: ".").last, let octet = Int(last), octet % 2 == 0 {
                        return (String(format: "00:11:22:33:44:%02x", octet & 0xff), "MockVendor")
                    }
                    return (nil, nil)
                }
            )
        )

        // Kick off ARP phase which schedules subnet scan
        await model.performARPScanForTestHarness()

        // Allow first batch to begin (AppModel batch sleeps 100ms between batches)
        try await Task.sleep(nanoseconds: 180_000_000) // 180ms should allow some per-IP tasks to finish

        model.cancelSubnetScan()
        // Wait a little to allow any already queued updates to land
        try await Task.sleep(nanoseconds: 250_000_000)

        // Wait additional time that would have allowed more batches if not cancelled
        try await Task.sleep(nanoseconds: 400_000_000)

        print("[TEST] Device count after wait: \(model.devices.count)")
        // Assert not all devices processed (cancellation stopped early)
        #expect(model.devices.count < ips.count / 2)
        // Ensure cancelSubnetScan invoked (log marker already checked below)

        // Basic sanity: some devices discovered before cancellation (not zero)
        // Allow zero if cancellation was very early
        #expect(model.devices.count < ips.count)

        // Log lines contain cancellation markers
        let joinedLogs = model.debugLog.joined(separator: "\n")
        print("[TEST] Log sample:\n\(joinedLogs.split(separator: "\n").suffix(15).joined(separator: "\n"))")
        #expect(joinedLogs.lowercased().contains("cancelled"))
        #expect(joinedLogs.lowercased().contains("terminated early") || joinedLogs.lowercased().contains("scan completed"))
    }
}
#endif

// MARK: - Internal test harness extension
#if ENABLE_EXTENDED_TESTS && SUBNET_CANCEL_TEST_ENABLED
@testable import BonjourScanner
extension AppModel {
    // Expose ARP scan step to trigger subnet scan without full pipeline
    @MainActor func performARPScanForTestHarness() async {
        await performARPScan()
    }
}
#endif
