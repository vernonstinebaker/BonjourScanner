@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// BJS-25: Validate that duplicate found events within cooldown do not enqueue multiple resolves,
/// and that after a simulated resolve completion the same service can be resolved again.
@MainActor
struct BonjourResolveDedupeCooldownTests {
    @Test func testDuplicateFoundSuppressedUntilResolveCompletes() async throws {
        let logger = LoggingService.Logger(maxSize: 200)
        let logging = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: logging, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)

        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: logging, browser: browser)
        service.setDeviceStore(store)

        service.startDiscovery()
        // Small readiness delay to ensure events task starts consuming before first emitted event
        try? await Task.sleep(nanoseconds: 50_000_000)
        let name = "DedupeTest"
        let type = "_http._tcp."
        let domain = "local."

        // Emit first found -> should trigger one in-flight resolve
        browser.testEmitFound(name: name, type: type, domain: domain)
        try? await waitUntilAsync({ service.__test_getInFlightCount() == 1 }, timeoutMS: 1500)
        #expect(service.__test_getInFlightCount() == 1)

        // Emit duplicate quickly -> should be ignored (still 1 in-flight)
        browser.testEmitFound(name: name, type: type, domain: domain)
        try? await Task.sleep(nanoseconds: 150_000_000)
        #expect(service.__test_getInFlightCount() == 1)

        // Simulate failed resolve to clear in-flight state
        let fake = NetService(domain: domain, type: type, name: name)
        service.netService(fake, didNotResolve: [:])
        try? await waitUntilAsync({ service.__test_getInFlightCount() == 0 }, timeoutMS: 1500)
        #expect(service.__test_getInFlightCount() == 0)

        // Emit again after clear -> should enqueue again
        browser.testEmitFound(name: name, type: type, domain: domain)
        try? await waitUntilAsync({ service.__test_getInFlightCount() == 1 }, timeoutMS: 1500)
        #expect(service.__test_getInFlightCount() == 1)
    }
}

@MainActor
private func waitUntilAsync(_ predicate: @escaping () -> Bool, timeoutMS: UInt64) async throws {
    let deadline = Date().addingTimeInterval(Double(timeoutMS)/1000.0)
    while Date() < deadline {
        if predicate() { return }
        try? await Task.sleep(nanoseconds: 50_000_000)
    }
    throw NSError(domain: "WaitTimeout", code: 1)
}
