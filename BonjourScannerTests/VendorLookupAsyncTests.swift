// filepath: BonjourScannerTests/VendorLookupAsyncTests.swift
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// Verifies that vendor enrichment occurs asynchronously via VendorLookupService (BJS-6)
struct VendorLookupAsyncTests {

    /// Mock vendor lookup service that injects an artificial delay and records lookups
    actor MockVendorLookup: VendorLookupServiceProtocol {
        let delayNanos: UInt64
        var calls: [String] = []
        let result: String?
        init(delayMS: Int = 30, result: String?) {
            self.delayNanos = UInt64(delayMS) * 1_000_000
            self.result = result
        }
        func lookup(mac: String) async -> String? {
            calls.append(mac)
            try? await Task.sleep(nanoseconds: delayNanos)
            return result
        }
    }

    @MainActor
    private func makeStore(mock: MockVendorLookup) -> DeviceStore {
        let logger = LoggingService.Logger(maxSize: 200)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classification, vendorLookup: mock, loadFromICloud: false)
        classification.updateDeviceStore(store)
        return store
    }

    @MainActor
    @Test func testAsyncVendorEnrichmentUpdatesDeviceEventually() async throws {
        let mock = MockVendorLookup(result: "TestVendor")
        let store = makeStore(mock: mock)

        // Create device via ARP path simulation (will trigger enrichment)
        store.updateDeviceWithARPInfo(ip: "192.168.1.200", mac: "AA:BB:CC:DD:EE:FF")
        #expect(store.devices["192.168.1.200"]?.vendor == nil) // initially nil

        // Allow initial scheduling for vendor lookup
        try? await Task.sleep(nanoseconds: 60_000_000)
        // Wait up to 2s for enrichment (allowing for actor hops)
        let enriched = await waitFor(timeout: 2.0, pollInterval: 0.04) {
            await store.devices["192.168.1.200"]?.vendor == "TestVendor"
        }
        #expect(enriched)
    }

    @MainActor
    @Test func testNoDuplicateLookupAfterCaching() async throws {
        let mock = MockVendorLookup(result: "VendorX")
        let store = makeStore(mock: mock)
        store.updateDeviceWithARPInfo(ip: "10.0.0.5", mac: "11:22:33:44:55:66")
        // Allow initial scheduling for vendor lookup
        try? await Task.sleep(nanoseconds: 60_000_000)
        // Wait for enrichment (polling helper, 2s for consistency)
        let enriched = await waitFor(timeout: 2.0, pollInterval: 0.04) {
            await store.devices["10.0.0.5"]?.vendor == "VendorX"
        }
        #expect(enriched)

        // Re-trigger ARP info (should not perform a second lookup because vendor is set)
        store.updateDeviceWithARPInfo(ip: "10.0.0.5", mac: "11:22:33:44:55:66")
        // Allow a brief window to ensure no new lookup happens
        let noExtra = await waitFor(timeout: 0.3, pollInterval: 0.05) {
            let calls = await mock.calls
            return calls.count > 1
        }
        // noExtra should remain false because count should stay 1
        let calls = await mock.calls
        #expect(!noExtra)
        #expect(calls.count == 1)
    }
}
