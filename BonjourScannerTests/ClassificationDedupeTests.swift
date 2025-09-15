@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// Tests for ClassificationDedupeCoordinator (BJS-5)
struct ClassificationDedupeTests {
    @MainActor
    private func makeStore() -> DeviceStore {
        let logger = LoggingService.Logger(maxSize: 100)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)
        return store
    }

    @MainActor
    @MainActor
    @Test func testBurstUpdatesCollapseToSingleClassification() async throws {
        let store = makeStore()
        guard let classificationService = (Mirror(reflecting: store).children.first { $0.label == "classificationService" }?.value) as? DeviceClassificationService else {
            #expect(false)
            return
        }

        var invocationCount = 0
        classificationService.applyInvocationHandler = { _ in invocationCount += 1 }

        let key = "burst.local"
        var device = Device(hostname: key, ips: ["192.168.0.10"], services: [ServiceInfo(name: "AirPlay", port: 7000, type: "_airplay._tcp")], firstSeen: Date(), lastSeen: Date(), discoveryMethod: .bonjour)

        // Emit rapid succession of updates (simulate service accumulation)
        for i in 0..<5 {
            device.services.insert(ServiceInfo(name: "Extra\(i)", port: 8000 + i, type: "_http._tcp"))
            store.updateDevice(key: key, device: device, classify: true)
        }

        // Wait until classification invoked using polling helper (<=2s to reduce flakiness under load)
        let invoked = await waitFor(timeout: 2.0, pollInterval: 0.05) {
            invocationCount > 0
        }
        #expect(invoked)
        #expect(invocationCount == 1)
    }
}
