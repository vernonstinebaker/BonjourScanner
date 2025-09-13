// filepath: BonjourScannerTests/SnapshotStoreTests.swift
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct SnapshotStoreTests {
    @MainActor
    @Test
    func testSnapshotRoundTrip() throws {
        // Arrange temp URL
        let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let fileURL = tmpDir.appendingPathComponent("devices_snapshot_test.json")
        // Ensure clean slate
        try? FileManager.default.removeItem(at: fileURL)

        let store = DeviceSnapshotStore.Store(url: fileURL)
        let device = Device(hostname: "test-host", ips: ["192.168.1.50"], services: [], mac: "00:11:22:33:44:55", vendor: "TestVendor", deviceType: "Test", modelHint: nil, deviceTypeConfidence: .high, classificationReason: "unit-test", firstSeen: Date(timeIntervalSince1970: 0), lastSeen: Date(timeIntervalSince1970: 1), discoveryMethod: .bonjour)
        let devices: [String: Device] = ["192.168.1.50": device]

        // Act: save then load
        try store.save(devices: devices, metadata: ["savedAt": "test"])
        let loaded = try store.load()

        // Assert
        #expect(loaded != nil)
        #expect(loaded?.count == 1)
        #expect(loaded?["192.168.1.50"]?.hostname == "test-host")
        #expect(loaded?["192.168.1.50"]?.mac == "00:11:22:33:44:55")
    }
}
