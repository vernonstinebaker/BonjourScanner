// filepath: BonjourScannerTests/AppModelTests.swift
#if ENABLE_EXTENDED_TESTS
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct AppModelTests {

    @MainActor
    @Test func testAppModelPublishesDeviceSnapshots() async throws {
        let appModel = AppModel(loadFromICloud: false)
        // Initially empty
        #expect(appModel.devices.isEmpty)
        // Update device via underlying store
        let device = Device(hostname: "Snapshot.local", ips: ["192.168.1.77"], services: [])
        appModel.deviceStore.updateDevice(key: "Snapshot.local", device: device)
        // Allow combine sink to propagate
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(appModel.devices["Snapshot.local"]?.hostname == "Snapshot.local")
        appModel.__test_shutdown()
    }

    @MainActor
    @Test func testPauseResumeToggle() async throws {
        let appModel = AppModel(loadFromICloud: false)
        #expect(appModel.isPaused == false)
        appModel.pause()
        #expect(appModel.isPaused == true)
        appModel.resume()
        #expect(appModel.isPaused == false)
        appModel.togglePauseResume()
        #expect(appModel.isPaused == true)
        appModel.togglePauseResume()
        #expect(appModel.isPaused == false)
        appModel.__test_shutdown()
    }
}
#endif
