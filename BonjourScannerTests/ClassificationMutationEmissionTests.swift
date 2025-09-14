import XCTest
@testable import BonjourScanner

@MainActor
final class ClassificationMutationEmissionTests: XCTestCase {
    func testClassificationUpdatedMutationEmitted() async throws {
        let logger = LoggingService.Logger(maxSize: 100)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classificationService = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classificationService, loadFromICloud: false)
        classificationService.updateDeviceStore(store)

        // Seed device with service triggering classification
        let key = "classify.local"
        let device = Device(hostname: key, ips: ["10.0.0.5"], services: [ServiceInfo(name: "AirPlay", port: 7000, type: "_airplay._tcp")], firstSeen: Date(), lastSeen: Date(), discoveryMethod: .bonjour)
        store.updateDevice(key: key, device: device, classify: true)

        var iterator = store.mutationStream.makeAsyncIterator()
        var sawClassification = false
        let deadline = Date().addingTimeInterval(2.0)
        while Date() < deadline, let next = await iterator.next() {
            if case .classificationUpdated(let mKey, let type, _, _) = next, mKey == key {
                XCTAssertNotNil(type)
                sawClassification = true
                break
            }
        }
        XCTAssertTrue(sawClassification, "Expected classificationUpdated mutation")
    }
}
