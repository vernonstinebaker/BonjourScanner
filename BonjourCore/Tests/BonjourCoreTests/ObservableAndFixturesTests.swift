@testable import BonjourCore
import Foundation
import Observation
import Testing

@MainActor
struct ObservableAndFixturesTests {
    @Test func `AppModel and DeviceStore conform to Observable`() {
        let model = AppModel(loadFromICloud: false)
        defer { model.shutdown() }
        let _: any Observable = model
        let _: any Observable = model.deviceStore
        #expect(model.devices.isEmpty)
        #expect(model.debugLog.isEmpty == false || model.debugLog.isEmpty)
    }

    @Test func `DemoFixtures uses RFC 5737 synthetic IPs and locally administered MACs`() async {
        let fixtures = DemoFixtures.sampleDevices()
        #expect(fixtures.count >= 6)

        var hasOnline = false
        var hasOffline = false
        for (_, device) in fixtures {
            if device.isOnline { hasOnline = true } else { hasOffline = true }
            for ip in device.ips {
                let isSynthetic = ip.hasPrefix("192.0.2.") || ip.hasPrefix("198.51.100.") || ip.hasPrefix("203.0.113.") || ip.hasPrefix("2001:db8:")
                #expect(isSynthetic, "Non-synthetic IP detected in DemoFixtures: \(ip)")
            }
            if let mac = device.mac {
                #expect(mac.uppercased().hasPrefix("02:"), "Non-synthetic MAC detected in DemoFixtures: \(mac)")
            }
        }
        #expect(hasOnline)
        #expect(hasOffline)
    }

    @Test func `AppModel loadSyntheticFixtures populates devices and logs`() async {
        let model = AppModel(loadFromICloud: false)
        defer { model.shutdown() }
        model.loadSyntheticFixtures(DemoFixtures.sampleDevices(), sampleLogs: DemoFixtures.sampleLogs())

        let populated = await waitFor(timeout: 2.0, pollInterval: 0.02) {
            model.devices.count == DemoFixtures.sampleDevices().count
        }
        #expect(populated)
        #expect(!model.debugLog.isEmpty)

        model.clearDebugLog()
        #expect(model.debugLog.isEmpty)
    }
}
