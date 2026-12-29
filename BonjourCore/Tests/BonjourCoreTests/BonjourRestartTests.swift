@testable import BonjourCore
import Foundation
import Testing

@Suite("Bonjour discovery restart and resume")
struct BonjourRestartTests {
    @MainActor
    @Test func startDiscoveryResumesAfterStopAndReceivesEvents() async {
        let logger = LoggingService.Logger(maxSize: 100)
        let coordinator = LoggingCoordinator(logger: logger) { _ in }
        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: coordinator, browser: browser)

        service.startDiscovery()
        service.stopDiscovery()
        service.startDiscovery()

        browser.testEmitFound(name: "ResumedHost", type: "_airplay._tcp.", domain: "local.")
        let received = await waitForSync(timeout: 1.0) {
            service.__test_getInFlightCount() == 1
        }
        #expect(received)
        service.stopDiscovery()
    }

    @MainActor
    @Test func restartDiscoveryClearsInFlightStateAndResubscribes() async {
        let logger = LoggingService.Logger(maxSize: 100)
        let coordinator = LoggingCoordinator(logger: logger) { _ in }
        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: coordinator, browser: browser)

        service.startDiscovery()
        browser.testEmitFound(name: "StaleHost", type: "_http._tcp.", domain: "local.")
        let firstSeen = await waitForSync(timeout: 1.0) {
            service.__test_getInFlightCount() == 1
        }
        #expect(firstSeen)

        service.restartDiscovery()
        #expect(service.__test_getInFlightCount() == 0)

        browser.testEmitFound(name: "FreshHost", type: "_http._tcp.", domain: "local.")
        let secondSeen = await waitForSync(timeout: 1.0) {
            service.__test_getInFlightCount() == 1
        }
        #expect(secondSeen)
        service.stopDiscovery()
    }
}
