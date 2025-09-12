// filepath: BonjourScannerTests/BonjourBrowserTests.swift
@preconcurrency import Testing
@testable import BonjourScanner

struct BonjourBrowserTests {
    @Test func testBonjourBrowserEmitsEvents() async {
        let browser = BonjourBrowser()
        var received: [BonjourEvent] = []

        let task = Task {
            var iterator = browser.events().makeAsyncIterator()
            // Collect first 3 events then cancel
            while let event = await iterator.next() {
                received.append(event)
                if received.count >= 3 { break }
            }
        }

        // Emit test events via test hooks
        browser.testEmitFound(name: "Device1", type: "_http._tcp", domain: "local.")
        browser.testEmitRemoved(name: "Device1", type: "_http._tcp", domain: "local.")
        browser.testEmitError("simulated")

        // Give the async task a moment
        try? await Task.sleep(nanoseconds: 50_000_000)
        task.cancel()

        #expect(received.count == 3)
        #expect(received.first == .found(name: "Device1", type: "_http._tcp", domain: "local."))
        #expect(received.dropFirst().first == .removed(name: "Device1", type: "_http._tcp", domain: "local."))
        #expect(received.last == .error(message: "simulated"))
    }
}
