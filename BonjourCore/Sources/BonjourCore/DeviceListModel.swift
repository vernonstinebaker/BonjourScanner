import Foundation

public struct DeviceListModel: Sendable {
    public let devices: [String: Device]
    public let searchText: String
    public let selectedDeviceType: String?
    public let selectedVendor: String?

    public init(devices: [String: Device], searchText: String, selectedDeviceType: String?, selectedVendor: String?) {
        self.devices = devices
        self.searchText = searchText
        self.selectedDeviceType = selectedDeviceType
        self.selectedVendor = selectedVendor
    }

    public var filteredDevices: [String: Device] {
        var result = devices
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter { _, device in
                if device.hostname.lowercased().contains(query) { return true }
                if device.ips.contains(where: { $0.lowercased().contains(query) }) { return true }
                if device.mac?.lowercased().contains(query) == true { return true }
                if device.vendor?.lowercased().contains(query) == true { return true }
                if device.deviceType?.lowercased().contains(query) == true { return true }
                return device.services.contains { service in
                    service.displayName.lowercased().contains(query) ||
                    service.name.lowercased().contains(query) ||
                    service.type.lowercased().contains(query) ||
                    String(service.port).contains(query)
                }
            }
        }
        if let deviceType = selectedDeviceType {
            result = result.filter { $0.value.deviceType == deviceType }
        }
        if let vendor = selectedVendor {
            result = result.filter { $0.value.vendor == vendor }
        }
        return result
    }

    public var filteredKeys: [String] {
        Array(filteredDevices.keys).sorted { k1, k2 in
            guard let d1 = filteredDevices[k1], let d2 = filteredDevices[k2] else { return false }
            let ip1 = IPHeuristics.bestDisplayIP(d1.ips) ?? ""
            let ip2 = IPHeuristics.bestDisplayIP(d2.ips) ?? ""
            return IPHeuristics.compareDevices(ip1: ip1, ip2: ip2)
        }
    }

    public var availableDeviceTypes: [String] { Set(devices.values.compactMap { $0.deviceType }).sorted() }
    public var availableVendors: [String] { Set(devices.values.compactMap { $0.vendor }).sorted() }

    public var deviceCount: Int { devices.count }
    public var onlineCount: Int { devices.values.filter { $0.isOnline }.count }
    public var serviceCount: Int {
        devices.values.reduce(0) { partial, device in
            partial + Set(device.services.map { $0.displayName }).count
        }
    }
}
