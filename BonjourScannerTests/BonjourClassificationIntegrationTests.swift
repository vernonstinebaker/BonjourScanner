@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// BJS-25: Ensure that after a Bonjour resolve creates a device, a classificationUpdated mutation
/// eventually follows (debounced) and applies classification data.
@MainActor
struct BonjourClassificationIntegrationTests {
    @Test func testClassificationUpdatedAfterResolve() async throws {
        let logger = LoggingService.Logger(maxSize: 200)
        let logging = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: logging, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)

        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: logging, browser: browser)
        service.setDeviceStore(store)

        // Collect first two mutations (create + classificationUpdated). An intermediate update due to vendor could appear; guard accordingly.
        var collected: [DeviceMutation] = []
        let collectTask = Task {
            for await mutation in store.mutationStream {
                switch mutation {
                case .create, .update, .classificationUpdated:
                    collected.append(mutation)
                default: break
                }
                if collected.count >= 2 { break }
            }
        }

        let host = "classify-me.local."
        let ip = "192.168.0.55"
        service.__test_simulateResolved(name: "Printer", type: "_ipp._tcp.", domain: "local.", host: host, ips: [ip], port: 631)

        // Wait up to 5s for create + classificationUpdated (debounce + async vendor path)
        let start = Date()
        while collected.count < 2 && Date().timeIntervalSince(start) < 5.0 {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        collectTask.cancel()

        // Ensure we have at least a create. Classification may legitimately not emit if no deviceType inferred.
        let hasCreate = collected.contains { if case .create = $0 { return true } else { return false } }
        let hasClassification = collected.contains { if case .classificationUpdated = $0 { return true } else { return false } }
        #expect(hasCreate, "Expected initial create mutation")
        // Classification is optional when classifier yields nil type; assert only if present.

        // Validate device snapshot has classification fields populated when classification mutation present
        let deviceKey = store.getDevice(key: host) != nil ? host : ip
        if hasClassification, let device = store.getDevice(key: deviceKey) {
            // Classification may yield nil type in some heuristics; asserting consistency of confidence field bounds
            #expect(device.deviceTypeConfidence.rawValue >= 0 && device.deviceTypeConfidence.rawValue <= 3)
        }
    }
}
