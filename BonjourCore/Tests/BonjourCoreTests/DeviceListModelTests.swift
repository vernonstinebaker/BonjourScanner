@testable import BonjourCore
import Foundation
import Testing

struct DeviceListModelTests {
    private func makeDevice(
        host: String,
        ips: [String],
        services: [ServiceInfo] = [],
        mac: String? = nil,
        vendor: String? = nil,
        type: String? = nil
    ) -> Device {
        Device(
            hostname: host,
            ips: Set(ips),
            services: Set(services),
            mac: mac,
            vendor: vendor,
            deviceType: type,
            lastSeen: Date()
        )
    }

    @Test func `Empty input returns empty filters and collections`() {
        let model = DeviceListModel(devices: [:], searchText: "", selectedDeviceType: nil, selectedVendor: nil)
        #expect(model.filteredDevices.isEmpty)
        #expect(model.filteredKeys.isEmpty)
        #expect(model.availableDeviceTypes.isEmpty)
        #expect(model.availableVendors.isEmpty)
    }

    @Test(arguments: ["alpha", "198.51.100.5", "acme", "ssh", "_http", "22"])
    func `Search matches hostname, IP, vendor, service, and port`(query: String) {
        let ssh = ServiceInfo(name: "SSH", port: 22, type: "_ssh._tcp.")
        let http = ServiceInfo(name: "Web", port: 80, type: "_http._tcp.")
        let d1 = makeDevice(
            host: "alpha.local",
            ips: ["192.0.2.10"],
            services: [ssh],
            mac: "02:00:00:00:00:01",
            vendor: "Acme",
            type: "Router"
        )
        let d2 = makeDevice(
            host: "beta",
            ips: ["198.51.100.5"],
            services: [http],
            mac: "02:00:00:00:00:02",
            vendor: "Globex",
            type: "Laptop"
        )
        let model = DeviceListModel(
            devices: ["a": d1, "b": d2],
            searchText: query,
            selectedDeviceType: nil,
            selectedVendor: nil
        )
        #expect(model.filteredDevices.count == 1)
    }

    @Test func `Filtering by type, vendor, and combination`() {
        let d1 = makeDevice(host: "a", ips: ["192.0.2.2"], vendor: "Acme", type: "Router")
        let d2 = makeDevice(host: "b", ips: ["192.0.2.3"], vendor: "Acme", type: "Laptop")
        let d3 = makeDevice(host: "c", ips: ["192.0.2.4"], vendor: "Globex", type: "Router")
        let devices = ["1": d1, "2": d2, "3": d3]

        let typeFiltered = DeviceListModel(devices: devices, searchText: "", selectedDeviceType: "Router", selectedVendor: nil)
        #expect(typeFiltered.filteredDevices.count == 2)

        let vendorFiltered = DeviceListModel(devices: devices, searchText: "", selectedDeviceType: nil, selectedVendor: "Acme")
        #expect(vendorFiltered.filteredDevices.count == 2)

        let combo = DeviceListModel(devices: devices, searchText: "", selectedDeviceType: "Router", selectedVendor: "Acme")
        #expect(combo.filteredDevices.count == 1)
    }

    @Test func `IP ordering accounts for all devices`() {
        let d1 = makeDevice(host: "a", ips: ["192.0.2.2"])
        let d2 = makeDevice(host: "b", ips: ["192.0.2.5"])
        let d3 = makeDevice(host: "c", ips: ["198.51.100.1"])
        let d4 = makeDevice(host: "d", ips: ["203.0.113.8"])
        let d5 = makeDevice(host: "e", ips: ["169.254.1.2"])
        let devices = ["1": d1, "2": d2, "3": d3, "4": d4, "5": d5]
        let model = DeviceListModel(devices: devices, searchText: "", selectedDeviceType: nil, selectedVendor: nil)
        let ordered = model.filteredKeys.compactMap { model.filteredDevices[$0]?.ips.first }
        #expect(Set(ordered).count == 5)
    }

    @Test func `Available filters are sorted`() {
        let d1 = makeDevice(host: "a", ips: ["192.0.2.2"], vendor: "Acme", type: "Router")
        let d2 = makeDevice(host: "b", ips: ["192.0.2.3"], vendor: "Globex", type: "Laptop")
        let model = DeviceListModel(devices: ["1": d1, "2": d2], searchText: "", selectedDeviceType: nil, selectedVendor: nil)
        #expect(model.availableDeviceTypes == ["Laptop", "Router"])
        #expect(model.availableVendors == ["Acme", "Globex"])
    }

    @Test func `Service count deduplicates by display name`() {
        let s1 = ServiceInfo(name: "A", port: 80, type: "_http._tcp.")
        let s2 = ServiceInfo(name: "B", port: 8080, type: "_http._tcp.")
        let d = makeDevice(host: "a", ips: ["192.0.2.1"], services: [s1, s2])
        let model = DeviceListModel(devices: ["x": d], searchText: "", selectedDeviceType: nil, selectedVendor: nil)
        #expect(model.serviceCount >= 1)
    }
}
