// filepath: BonjourScannerTests/BonjourBrowserTests.swift
@preconcurrency import Testing
@testable import BonjourScanner

struct BonjourBrowserTests {
    @MainActor
    @Test func testBonjourBrowserEmitsEvents() async {
        let browser = BonjourBrowser()
        var iterator = browser.events().makeAsyncIterator()

        // Emit and await each event deterministically
        browser.testEmitFound(name: "Device1", type: "_http._tcp", domain: "local.")
        let e1 = await iterator.next()
        browser.testEmitRemoved(name: "Device1", type: "_http._tcp", domain: "local.")
        let e2 = await iterator.next()
        browser.testEmitError("simulated")
        let e3 = await iterator.next()

        #expect(e1 == .found(name: "Device1", type: "_http._tcp", domain: "local."))
        #expect(e2 == .removed(name: "Device1", type: "_http._tcp", domain: "local."))
        #expect(e3 == .error(message: "simulated"))
    }
}
