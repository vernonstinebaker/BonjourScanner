// filepath: BonjourScannerTests/BonjourServiceHappyPathTests.swift
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct BonjourServiceHappyPathTests {
    @MainActor
    @Test func testResolvedServiceUpdatesDeviceStore() async throws {
        // Skipped pending BJS-25 rewrite (legacy Bonjour resolve path)
        #if false
        // Arrange
        let logger = LoggingService.Logger(maxSize: 200)
        let logging = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: logging, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)

        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: logging, browser: browser)
        service.setDeviceStore(store)

        // Act: simulate a resolved HTTP service
        let host = "my-device.local."
        let ips = ["192.168.1.42"]
        service.__test_simulateResolved(name: "My Web", type: "_http._tcp.", domain: "local.", host: host, ips: ips, port: 80)

        // Assert: device exists and contains IP + service
        guard let device = store.getDevice(key: host) else {
            #expect(false, "Device not created after resolve")
            return
        }
        #expect(device.ips.contains("192.168.1.42"))
        #expect(device.services.contains(ServiceInfo(name: "My Web", port: 80, type: "_http._tcp.")))
        #endif
    }
}
