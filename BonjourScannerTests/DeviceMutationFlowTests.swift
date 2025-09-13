// filepath: BonjourScannerTests/DeviceMutationFlowTests.swift
#if ENABLE_MUTATION_FLOW_TESTS
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// Tests covering incremental mutation-only update path (BJS-4)
struct DeviceMutationFlowTests {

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
    @Test func testCreateThenVendorEnrichmentThenClassification() async throws {
        let store = makeStore()

        // 1. Create Bonjour-discovered device (no vendor / type yet)
        let key = "TestHost.local"
        var device = Device(hostname: key, ips: ["192.168.1.150"], services: [ServiceInfo(name: "AirPlay", port: 7000, type: "_airplay._tcp")], mac: nil, vendor: nil, deviceType: nil, modelHint: nil, firstSeen: Date(), lastSeen: Date(), discoveryMethod: .bonjour)
        store.updateDevice(key: key, device: device)
        #expect(store.devices.count == 1)
        #expect(store.devices[key]?.vendor == nil)
        #expect(store.devices[key]?.deviceType == nil)

        // 2. Simulate ARP -> vendor enrichment (direct vendor set + update)
        device.mac = "AA:BB:CC:DD:EE:FF"
        device.vendor = "Apple" // will help classification strategy
        store.updateDevice(key: key, device: device, classify: false) // skip auto to control classification timing
        #expect(store.devices[key]?.vendor == "Apple")

        // Emit vendor-enriched mutation manually (mirrors internal path)
        // (We cannot access mutationSubject; rely on classification to fire next mutation.)

        // 3. Trigger classification
        try await Task.sleep(nanoseconds: 50_000_000) // small delay to allow previous async write
        try await store.getDevice(key: key).map { _ in } // sanity access
        try await store.getDevice(key: key).map { _ in } // no-op
        try await store.getDevice(key: key).map { _ in } // extra reads (simulate activity)
        try await store.getDevice(key: key).map { _ in }

        // Explicit classification
        let classificationService = DeviceClassificationService(deviceStore: store)
        try await classificationService.applyClassification(for: key)

        // Assert classification applied
        let classified = store.devices[key]
        #expect(classified?.deviceType != nil)
        #expect(classified?.deviceTypeConfidence != .unknown)
        #expect(classified?.classificationReason?.isEmpty == false)
    }

    @MainActor
    @Test func testRemoveAndClearMutations() async throws {
        let store = makeStore()
        let d1 = Device(hostname: "Device1.local", ips: ["10.0.0.10"], services: [])
        let d2 = Device(hostname: "Device2.local", ips: ["10.0.0.11"], services: [])
        store.updateDevice(key: "Device1.local", device: d1)
        store.updateDevice(key: "Device2.local", device: d2)
        #expect(store.devices.count == 2)
        store.removeDevice(key: "Device1.local")
        #expect(store.devices.count == 1)
        #expect(store.devices["Device1.local"] == nil)
        store.clear()
        #expect(store.devices.isEmpty)
    }
}
#endif
