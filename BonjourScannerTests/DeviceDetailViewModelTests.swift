import BonjourCore
@testable import BonjourScanner
import Foundation
import Observation
import Testing

@MainActor
struct DeviceDetailViewModelTests {
    private func makeStore() -> DeviceStore {
        let logger = LoggingService.Logger(maxSize: 50)
        let coordinator = LoggingCoordinator(logger: logger) { _ in }
        let classifier = DeviceClassificationService(repository: nil)
        let store = DeviceStore(
            loggingCoordinator: coordinator,
            classificationService: classifier,
            loadFromICloud: false
        )
        classifier.updateDeviceStore(store)
        return store
    }

    @Test func `Tracks live updates from Observable DeviceStore`() {
        let store = makeStore()
        let key = "192.0.2.10"
        let initial = Device(
            hostname: "studio-mac.local.",
            ips: [key],
            services: [],
            deviceType: nil,
            firstSeen: Date(),
            lastSeen: Date(),
            discoveryMethod: .bonjour
        )
        store.updateDevice(key: key, device: initial, classify: false)

        let vm = DeviceDetailViewModel(deviceStore: store, deviceKey: key, initialDevice: initial)
        let _: any Observable = vm
        #expect(vm.cleanHostname == "studio-mac")
        #expect(vm.serviceStats.portRange == nil)
        #expect(vm.isOnline)

        var updated = initial
        updated.deviceType = "Mac Studio"
        updated.services = [
            ServiceInfo(name: "SSH", port: 22, type: "_ssh._tcp."),
            ServiceInfo(name: "Web", port: 443, type: "_https._tcp.")
        ]
        store.updateDevice(key: key, device: updated, classify: false)

        #expect(vm.device.deviceType == "Mac Studio")
        #expect(vm.serviceStats.totalCount == 2)
        #expect(vm.serviceStats.uniqueTypes == 2)
        #expect(vm.serviceStats.portRange?.min == 22)
        #expect(vm.serviceStats.portRange?.max == 443)
        #expect(vm.iconName == "desktopcomputer")
    }

    @Test func `Empty services yields nil port range without crashing`() {
        let store = makeStore()
        let device = Device(hostname: "empty.local", ips: ["192.0.2.99"], services: [])
        let vm = DeviceDetailViewModel(deviceStore: store, deviceKey: "192.0.2.99", initialDevice: device)
        #expect(vm.cleanHostname == "empty")
        #expect(vm.serviceStats.totalCount == 0)
        #expect(vm.serviceStats.portRange == nil)
        #expect(!vm.isOnline)
    }
}
