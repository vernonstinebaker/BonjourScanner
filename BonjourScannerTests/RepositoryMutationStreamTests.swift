import XCTest
@testable import BonjourScanner

@MainActor
final class RepositoryMutationStreamTests: XCTestCase {
    func testRepositoryEmitsCreateUpdateRemoveClear() async throws {
        let logger = LoggingService.Logger(maxSize: 100)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classificationService = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classificationService, loadFromICloud: false)
        classificationService.updateDeviceStore(store)

        let deviceKey = "device.local"
        let base = Device(hostname: deviceKey, ips: ["192.168.1.10"], services: [], mac: nil, vendor: nil, deviceType: nil, modelHint: nil, firstSeen: Date(), lastSeen: Date(), discoveryMethod: .bonjour)

        var collected: [DeviceMutation] = []
        let collectTask = Task { @MainActor in
            var iterator = store.mutationStream.makeAsyncIterator()
            while collected.count < 4 {
                guard let next = await iterator.next() else { break }
                collected.append(next)
            }
        }

        // Act: create
        store.updateDevice(key: deviceKey, device: base, classify: false)
        // Update
        var updated = base
        updated.mac = "AA:BB:CC:DD:EE:FF"
        store.updateDevice(key: deviceKey, device: updated, classify: false)
        // Remove
        store.removeDevice(key: deviceKey)
        // Clear
        store.clear()

        // Add timeout safeguard to avoid hanging the test runner
        // Poll for expected number of mutations (<= 1s)
        let allArrived = await waitFor(timeout: 1.0, pollInterval: 0.02) {
            collected.count == 4
        }
        collectTask.cancel()
        XCTAssertTrue(allArrived, "Timed out waiting for 4 mutations; got \(collected.count)")

        XCTAssertEqual(collected.count, 4, "Expected 4 mutations (create, update, remove, clear); got \(collected.count)")
        if collected.count == 4 {
            if case .create(let key, _) = collected[0] { XCTAssertEqual(key, deviceKey) } else { XCTFail("Expected create first") }
            if case .update(let key, let dev) = collected[1] { XCTAssertEqual(key, deviceKey); XCTAssertEqual(dev.mac, "AA:BB:CC:DD:EE:FF") } else { XCTFail("Expected update second") }
            if case .remove(let key) = collected[2] { XCTAssertEqual(key, deviceKey) } else { XCTFail("Expected remove third") }
            if case .clear = collected[3] {} else { XCTFail("Expected clear fourth") }
        }
    }
}
