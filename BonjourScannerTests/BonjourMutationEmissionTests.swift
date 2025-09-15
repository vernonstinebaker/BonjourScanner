@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// BJS-25: Validate that resolving a Bonjour service produces a create mutation, and a subsequent
/// resolve for the same device with an additional service yields an update mutation (not create).
@MainActor
struct BonjourMutationEmissionTests {
    @Test func testCreateThenUpdateMutationsOnResolves() async throws {
        let logger = LoggingService.Logger(maxSize: 200)
        let logging = LoggingCoordinator(logger: logger) { _ in }
        let classification = DeviceClassificationService(repository: nil)
        let store = DeviceStore(loggingCoordinator: logging, classificationService: classification, loadFromICloud: false)
        classification.updateDeviceStore(store)

        let browser = BonjourBrowser(enableSystemBrowsing: false)
        let service = BonjourService(logger: logger, loggingCoordinator: logging, browser: browser)
        service.setDeviceStore(store)

        // Collect first two repository mutations from DeviceStore.mutationStream
        var collected: [DeviceMutation] = []
        let collectTask = Task {
            for await mutation in store.mutationStream {
                collected.append(mutation)
                if collected.count == 2 { break }
            }
        }

        // First simulated resolve (HTTP)
        let host = "device-a.local."
        service.__test_simulateResolved(name: "Web", type: "_http._tcp.", domain: "local.", host: host, ips: ["192.168.0.10"], port: 80)

        // Second simulated resolve adds an additional service (SSH)
        // Use small delay to allow first mutation to propagate
        try? await Task.sleep(nanoseconds: 100_000_000)
        service.__test_simulateResolved(name: "SSH", type: "_ssh._tcp.", domain: "local.", host: host, ips: ["192.168.0.10"], port: 22)

        // Wait for both mutations or timeout
        let start = Date()
        while collected.count < 2 && Date().timeIntervalSince(start) < 2.0 {
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        collectTask.cancel()

        #expect(collected.count == 2, "Expected two mutations (create, update)")
        guard collected.count == 2 else { return }

        // Validate first is create, second is update for same key
        let createKey: String
        switch collected[0] {
        case let .create(key, device):
            createKey = key
            #expect(device.services.contains(ServiceInfo(name: "Web", port: 80, type: "_http._tcp.")))
        default:
            #expect(false, "First mutation should be create")
            return
        }
        switch collected[1] {
        case let .update(key, device):
            #expect(key == createKey, "Update should target same device key")
            #expect(device.services.contains(ServiceInfo(name: "SSH", port: 22, type: "_ssh._tcp.")))
            #expect(device.services.count == 2, "Expected both services merged")
        default:
            #expect(false, "Second mutation should be update")
        }
    }
}
