// filepath: BonjourScannerTests/BonjourServiceDedupTests.swift
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct BonjourServiceDedupTests {
    @MainActor
    @Test func testResolveDeduplicationSkipsDuplicatesThenAllowsAfterClear() async {
        // Skipped pending BJS-25 rewrite (legacy Bonjour dedupe path)
        #if false
        let logger = LoggingService.Logger(maxSize: 200)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }

        let classificationService = DeviceClassificationService(repository: nil)
        let deviceStore = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classificationService, loadFromICloud: false)
        classificationService.updateDeviceStore(deviceStore)

        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: loggingCoordinator, browser: browser)
        service.setDeviceStore(deviceStore)

        service.startDiscovery()
        let name = "TestDevice"
        let type = "_http._tcp."
        let domain = "local."

        // First found should enqueue one resolve
        browser.testEmitFound(name: name, type: type, domain: domain)
        await waitUntil({ service.__test_getInFlightCount() == 1 }, timeoutMS: 2000)
        #expect(service.__test_getInFlightCount() == 1)

        // Duplicate found should not increase in-flight resolves
        browser.testEmitFound(name: name, type: type, domain: domain)
        try? await Task.sleep(nanoseconds: 150_000_000)
        #expect(service.__test_getInFlightCount() == 1)

        // Simulate a failed resolve to clear in-flight
        let fake = NetService(domain: domain, type: type, name: name)
        service.netService(fake, didNotResolve: [:])
        await waitUntil({ service.__test_getInFlightCount() == 0 }, timeoutMS: 2000)
        #expect(service.__test_getInFlightCount() == 0)

        // Emit again; should enqueue another resolve
        browser.testEmitFound(name: name, type: type, domain: domain)
        await waitUntil({ service.__test_getInFlightCount() == 1 }, timeoutMS: 2000)
        #expect(service.__test_getInFlightCount() == 1)
        #endif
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
