// filepath: BonjourScannerTests/SubnetScanCancellationTests.swift
#if ENABLE_EXTENDED_TESTS
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// BJS-13: Subnet scan cancellation integration test.
/// Validates that cancelling the active subnet scan halts further batch processing
/// and results in an incomplete device set plus appropriate log markers.
struct SubnetScanCancellationTests {
    @MainActor
    @Test func testSubnetScanCancellationStopsFurtherDeviceUpdates() async throws {
        // Provide a modest deterministic set of IPs so test completes quickly.
        let ips = (1...40).map { "192.168.1.\($0)" }
        // Simulated discovery: even octets yield a MAC after staged delay slices; respects cancellation between slices.
        let perIPDelayNS: UInt64 = 120_000_000 // 120ms total per IP (40ms * 3 steps)
        let model = AppModel(
            loadFromICloud: false,
            arpService: ARPService(
                simulatedSubnetIPs: ips,
                simulatedDiscover: { ip in
                    let steps = 3
                    for _ in 0..<steps {
                        if Task.isCancelled { return (nil, nil) }
                        try await Task.sleep(nanoseconds: perIPDelayNS / UInt64(steps))
                    }
                    if Task.isCancelled { return (nil, nil) }
                    if let last = ip.split(separator: ".").last, let octet = Int(last), octet % 2 == 0 {
                        return (String(format: "00:11:22:33:44:%02x", octet & 0xff), "MockVendor")
                    }
                    return (nil, nil)
                }
            )
        )

        // Kick off ARP phase which schedules subnet scan.
        await model.performARPScanForTestHarness()

        // Wait for first batch to complete (expect ~5 even-IP devices). Poll instead of fixed long sleeps.
        let firstBatchObserved = await waitFor(timeout: 0.4, pollInterval: 0.04) {
            await model.devices.count >= 4 // tolerate if one slower
        }
        #expect(firstBatchObserved)
        let preCancelCount = model.devices.count
        #expect(preCancelCount > 0)

        // Cancel ongoing subnet scan promptly after first batch.
        model.cancelSubnetScan()

        // Wait briefly for cancellation logs / remaining in-flight tasks.
        let cancellationLogged = await waitFor(timeout: 0.6, pollInterval: 0.05) {
            let logs = await model.debugLog.map { $0.lowercased() }
            return logs.contains { $0.contains("cancelled after batch") || $0.contains("terminated early") }
        }
        #expect(cancellationLogged)

        // Capture final device count after cancellation stabilization period.
        let finalStabilized = await waitFor(timeout: 0.5, pollInterval: 0.05) {
            // Consider stable if no growth for two consecutive polls; simple heuristic
            struct StaticHolder { static var lastCount: Int = -1; static var stableHits = 0 }
            let current = await model.devices.count
            if current == StaticHolder.lastCount { StaticHolder.stableHits += 1 } else { StaticHolder.stableHits = 0 }
            StaticHolder.lastCount = current
            return StaticHolder.stableHits >= 2
        }
        #expect(finalStabilized)
        let finalCount = model.devices.count

        // Assert not all (or near all) devices processed: cancellation stopped early progression.
        #expect(finalCount < ips.count / 2)

        // Assert limited growth post-cancel.
        #expect(finalCount <= preCancelCount + 5)

        // Log lines contain cancellation markers.
        let joinedLogs = model.debugLog.joined(separator: "\n").lowercased()
        #expect(joinedLogs.contains("cancelled"))
        #expect(joinedLogs.contains("terminated early") || joinedLogs.contains("scan completed"))

        // Explicit shutdown to avoid lingering background tasks
        model.__test_shutdown()
    }
}
#endif

// MARK: - Internal test harness extension
#if ENABLE_EXTENDED_TESTS
@testable import BonjourScanner
extension AppModel {
    // Expose ARP scan step to trigger subnet scan without full pipeline
    @MainActor func performARPScanForTestHarness() async {
        await performARPScan()
    }
}
#endif
