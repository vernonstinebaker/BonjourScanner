@testable import BonjourCore
import Foundation
import Testing

@MainActor
struct ClassificationMutationEmissionTests {
    @Test func `Classification updated mutation is emitted`() async throws {
        let logger = LoggingService.Logger(maxSize: 100)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classificationService = DeviceClassificationService(repository: nil)
        let store = DeviceStore(
            loggingCoordinator: loggingCoordinator,
            classificationService: classificationService,
            loadFromICloud: false
        )
        classificationService.updateDeviceStore(store)

        let key = "classify.local"
        let device = Device(
            hostname: key,
            ips: ["192.0.2.5"],
            services: [ServiceInfo(name: "AirPlay", port: 7000, type: "_airplay._tcp")],
            firstSeen: Date(),
            lastSeen: Date(),
            discoveryMethod: .bonjour
        )
        store.updateDevice(key: key, device: device, classify: true)

        var iterator = store.mutationStream.makeAsyncIterator()
        var sawClassification = false
        let deadline = Date().addingTimeInterval(2.0)
        while Date() < deadline, let next = await iterator.next() {
            if case .classificationUpdated(let mKey, let type, _, _) = next, mKey == key {
                #expect(type != nil)
                sawClassification = true
                break
            }
        }
        #expect(sawClassification, "Expected classificationUpdated mutation")
    }
}
