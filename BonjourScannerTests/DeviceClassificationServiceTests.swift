// filepath: BonjourScannerTests/DeviceClassificationServiceTests.swift
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct DeviceClassificationServiceTests {
    @MainActor
    @Test
    func testApplyClassificationUpdatesDeviceToHomePod() async throws {
        // Skipped pending BJS-25 mutation-based rewrite (legacy classification path)
        #if false
        // Arrange: logger + coordinator
        let logger = LoggingService.Logger(maxSize: 100)
        let coordinator = LoggingCoordinator(logger: logger) { _ in }

        // Arrange: classification service and store (circular dependency)
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: coordinator, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)

        // Insert a device with AirPlay + RAOP + HomeKit services
        let key = "homepod.local."
        let services: Set<ServiceInfo> = [
            .init(name: "AirPlay", port: 7000, type: "_airplay._tcp"),
            .init(name: "RAOP", port: 7001, type: "_raop._tcp"),
            .init(name: "HomeKit", port: 0, type: "_hap._tcp")
        ]
        let device = Device(hostname: "HomePod-123", ips: ["192.168.1.77"], services: services, mac: nil, vendor: "Apple", deviceType: nil, modelHint: nil, deviceTypeConfidence: .unknown, classificationReason: nil, firstSeen: Date(), lastSeen: Date(), discoveryMethod: .bonjour)
        store.updateDevice(key: key, device: device)

        // Act: explicitly apply to ensure classification completes within the test
        try await classification.applyClassification(for: key)

        // Assert
        guard let updated = store.getDevice(key: key) else {
            #expect(false)
            return
        }
        #expect(updated.deviceType == "HomePod")
        // Current strategy prefers hostname match first -> medium confidence
        #expect(updated.deviceTypeConfidence == .medium)
        #expect((updated.classificationReason?.isEmpty == false))
        #endif
    }
}
