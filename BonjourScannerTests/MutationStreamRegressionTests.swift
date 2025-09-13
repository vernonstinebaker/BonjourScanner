@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// Regression: Ensure mutationStream continues to emit after initial update (sink retained)
struct MutationStreamRegressionTests {
    @MainActor
    private func makeStore() -> DeviceStore {
        let logger = LoggingService.Logger(maxSize: 50)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)
        return store
    }

    /// Helper to await a mutation with timeout
    private func waitForMutation(_ stream: AsyncStream<DeviceMutation>, timeout: TimeInterval = 1.0) async -> DeviceMutation? {
        let deadline = Date().addingTimeInterval(timeout)
        var iterator = stream.makeAsyncIterator()
        while Date() < deadline {
            if let next = await iterator.next() { return next }
        }
        return nil
    }

    @MainActor
    @Test func testFirstMutationEmitted() async throws {
        let store = makeStore()
        let stream = store.mutationStream
        let device = Device(hostname: "first.local", ips: ["10.0.0.2"], services: [])
        store.updateDevice(key: "first.local", device: device, classify: false)
        let mutation = await waitForMutation(stream)
        #expect(mutation != nil)
        if case .create(let key, _) = mutation! {
            #expect(key == "first.local")
        } else {
            #expect(false) // expected create
        }
    }
}
