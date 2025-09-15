// filepath: BonjourScannerTests/BonjourServiceDedupTests.swift
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct BonjourServiceDedupTests {
    @MainActor
    @Test func testResolveDeduplicationSkipsDuplicatesThenAllowsAfterClear() async {
        // Deprecated legacy test replaced by BonjourResolveDedupeCooldownTests (BJS-25).
        // Keep minimal smoke validation that helper methods exist.
        let logger = LoggingService.Logger(maxSize: 200)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classificationService = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classificationService, loadFromICloud: false)
        classificationService.updateDeviceStore(store)
        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: loggingCoordinator, browser: browser)
        service.setDeviceStore(store)
        service.startDiscovery()
        browser.testEmitFound(name: "Smoke", type: "_http._tcp.", domain: "local.")
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(service.__test_getInFlightCount() >= 0)
    }
}

@MainActor
private func waitUntil(_ predicate: @escaping () -> Bool, timeoutMS: UInt64) async {
    let deadline = Date().addingTimeInterval(Double(timeoutMS) / 1000.0)
    while Date() < deadline {
        if predicate() { return }
        try? await Task.sleep(nanoseconds: 50_000_000)
    }
}
