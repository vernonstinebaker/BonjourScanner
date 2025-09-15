@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// Tests specifically validating AppModel's incremental mutation application (BJS-3)
struct AppModelMutationFlowTests {
    @MainActor
    @Test func testIncrementalMutationApplication() async throws {
        // Helper polling function
        func waitUntil(timeout: TimeInterval, interval: UInt64 = 20_000_000, condition: @escaping () -> Bool) async throws {
            let start = Date()
            while !condition() {
                if Date().timeIntervalSince(start) > timeout { break }
                try await Task.sleep(nanoseconds: interval)
            }
        }
        let model = AppModel(loadFromICloud: false, arpService: ARPService())

        // 1. Simulate Bonjour discovery create
        let key = "Device.local"
        // Brief yield to allow mutation stream consumer Task inside AppModel to start
        try await Task.sleep(nanoseconds: 30_000_000)
        model.deviceStore.updateDeviceWithBonjourInfo(
            key: key,
            hostname: key,
            ips: ["192.168.1.60"],
            services: [ServiceInfo(name: "Web", port: 80, type: "_http._tcp")]
        )
        // Await creation
        try await waitUntil(timeout: 2.0) { model.devices[key] != nil }
        #expect(model.devices[key] != nil)

        model.__test_shutdown()
    }
}
