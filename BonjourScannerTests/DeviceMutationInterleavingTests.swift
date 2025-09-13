@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// Stress test for interleaved mutations ensuring ordering & consistency (no vendorEnriched events expected)
struct DeviceMutationInterleavingTests {
    @MainActor
    private func makeStore() -> DeviceStore {
        let logger = LoggingService.Logger(maxSize: 200)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)
        return store
    }

    @MainActor
    @Test func testInterleavedCreatesUpdatesClassificationsRemovals() async throws {
        let store = makeStore()

        // Create several devices quickly
        for i in 0..<5 {
            let key = "Host\(i).local"
            let device = Device(hostname: key, ips: ["192.168.1.\(50 + i)"], services: [ServiceInfo(name: "Svc", port: 1000 + i, type: "_test._tcp")], firstSeen: Date(), lastSeen: Date(), discoveryMethod: .bonjour)
            store.updateDevice(key: key, device: device, classify: false)
        }
        #expect(store.devices.count == 5)

        // Interleave MAC/vendor updates and normal updates
        for i in 0..<5 {
            let key = "Host\(i).local"
            if var d = store.devices[key] {
                d.mac = String(format: "AA:BB:CC:DD:EE:%02d", i)
                store.updateDevice(key: key, device: d, classify: false)
            }
        }

        // Classification passes (simulate out-of-order async classification completions)
        for (key, _) in store.devices {
            let classificationService = DeviceClassificationService(deviceStore: store)
            try await classificationService.applyClassification(for: key)
        }

        // Remove a subset
        store.removeDevice(key: "Host1.local")
        store.removeDevice(key: "Host3.local")

        // Clear then recreate one to ensure clear semantics
        store.clear()
        #expect(store.devices.isEmpty)

        // Recreate after clear
        let key = "ReHost.local"
        let device = Device(hostname: key, ips: ["192.168.1.99"], services: [], firstSeen: Date(), lastSeen: Date(), discoveryMethod: .bonjour)
        store.updateDevice(key: key, device: device, classify: false)
        #expect(store.devices.count == 1)
    }
}
