// filepath: BonjourScannerTests/BonjourServiceHappyPathTests.swift
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct BonjourServiceHappyPathTests {
    @MainActor
    @Test func testResolvedServiceUpdatesDeviceStore() async throws {
        // Deprecated legacy test path replaced by BonjourMutationEmissionTests (BJS-25).
        // Keeping as thin assertion to ensure simulate helper still functions.
        let logger = LoggingService.Logger(maxSize: 200)
        let logging = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: logging, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)

        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: logging, browser: browser)
        service.setDeviceStore(store)

        let host = "legacy-check.local."
        service.__test_simulateResolved(name: "Legacy", type: "_http._tcp.", domain: "local.", host: host, ips: ["192.168.10.10"], port: 80)
        try? await Task.sleep(nanoseconds: 100_000_000)
        let device = store.getDevice(key: host)
        #expect(device != nil)
    }
}
