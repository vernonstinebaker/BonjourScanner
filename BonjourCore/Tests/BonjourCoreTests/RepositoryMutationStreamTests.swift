@testable import BonjourCore
import Foundation
import Testing

@MainActor
struct RepositoryMutationStreamTests {
    @Test func `Repository emits create, update, remove, and clear`() async throws {
        let logger = LoggingService.Logger(maxSize: 100)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classificationService = DeviceClassificationService(repository: nil)
        let store = DeviceStore(
            loggingCoordinator: loggingCoordinator,
            classificationService: classificationService,
            loadFromICloud: false
        )
        classificationService.updateDeviceStore(store)

        let deviceKey = "device.local"
        let base = Device(
            hostname: deviceKey,
            ips: ["192.0.2.10"],
            services: [],
            firstSeen: Date(),
            lastSeen: Date(),
            discoveryMethod: .bonjour
        )

        var collected: [DeviceMutation] = []
        let collectTask = Task { @MainActor in
            var iterator = store.mutationStream.makeAsyncIterator()
            while collected.count < 4 {
                guard let next = await iterator.next() else { break }
                collected.append(next)
            }
        }

        store.updateDevice(key: deviceKey, device: base, classify: false)
        var updated = base
        updated.mac = "02:00:00:00:00:FF"
        store.updateDevice(key: deviceKey, device: updated, classify: false)
        store.removeDevice(key: deviceKey)
        store.clear()

        let allArrived = await waitFor(timeout: 1.0, pollInterval: 0.02) {
            collected.count == 4
        }
        collectTask.cancel()
        try #require(allArrived, "Timed out waiting for 4 mutations; got \(collected.count)")
        try #require(collected.count == 4)

        if case .create(let key, _) = collected[0] {
            #expect(key == deviceKey)
        } else {
            Issue.record("Expected create mutation first, got \(collected[0])")
        }

        if case .update(let key, let dev) = collected[1] {
            #expect(key == deviceKey)
            #expect(dev.mac == "02:00:00:00:00:FF")
        } else {
            Issue.record("Expected update mutation second, got \(collected[1])")
        }

        if case .remove(let key) = collected[2] {
            #expect(key == deviceKey)
        } else {
            Issue.record("Expected remove mutation third, got \(collected[2])")
        }

        if case .clear = collected[3] {
            // Expected
        } else {
            Issue.record("Expected clear mutation fourth, got \(collected[3])")
        }
    }
}
