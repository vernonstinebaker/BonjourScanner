@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

/// Tests specifically validating AppModel's incremental mutation application (BJS-3)
struct AppModelMutationFlowTests {
    @MainActor
    @Test func testIncrementalMutationApplication() async throws {
        let model = AppModel(loadFromICloud: false, arpService: ARPService())

        // 1. Simulate Bonjour discovery create
        let key = "Device.local"
        model.deviceStore.updateDeviceWithBonjourInfo(
            key: key,
            hostname: key,
            ips: ["192.168.1.60"],
            services: [ServiceInfo(name: "Web", port: 80, type: "_http._tcp")]
        )
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(model.devices[key] != nil)

        // 2. Simulate ARP vendor enrichment (MAC + vendor) triggers update + vendorEnriched mutation
        model.deviceStore.updateDeviceWithARPInfo(ip: "192.168.1.60", mac: "00:11:22:33:44:66")
        try await Task.sleep(nanoseconds: 50_000_000)
        // Vendor may or may not be set depending on OUI file; ensure device still present
        #expect(model.devices[key] != nil)

        // 3. Force classification to ensure classificationUpdated processed incrementally
        if let classificationService = (model.classificationService as? DeviceClassificationService) {
            try await classificationService.applyClassification(for: key)
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        // Device still present
        #expect(model.devices[key] != nil)

        // 4. Remove device
        model.deviceStore.removeDevice(key: key)
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(model.devices[key] == nil)

        // 5. Clear to ensure no crash when already empty
        model.deviceStore.clear()
        try await Task.sleep(nanoseconds: 10_000_000)
        #expect(model.devices.isEmpty)
    }
}
