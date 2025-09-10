import Foundation

class DevicesViewModel: ObservableObject {
    @Published var scanner: BonjourScanner

    // Search and filter state
    @Published var searchText = ""
    @Published var selectedDeviceType: String?
    @Published var selectedVendor: String?
    @Published var sortOption: SortOption = .hostname
    @Published var sortAscending = true

    init(scanner: BonjourScanner) {
        self.scanner = scanner
    }

    // MARK: - Data Access
    var devices: [String: BonjourScanner.Device] { scanner.devices }

    // MARK: - Filtering and Search
    var filteredDevices: [String: BonjourScanner.Device] {
        var result = devices

        // Apply search filter
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter { key, device in
                device.hostname.lowercased().contains(query) ||
                device.ips.contains { $0.lowercased().contains(query) } ||
                device.mac?.lowercased().contains(query) == true ||
                device.vendor?.lowercased().contains(query) == true ||
                device.deviceType?.lowercased().contains(query) == true ||
                device.services.contains { service in
                    service.displayName.lowercased().contains(query) ||
                    service.name.lowercased().contains(query) ||
                    service.type.lowercased().contains(query) ||
                    String(service.port).contains(query)
                }
            }
        }

        // Apply device type filter
        if let deviceType = selectedDeviceType {
            result = result.filter { $0.value.deviceType == deviceType }
        }

        // Apply vendor filter
        if let vendor = selectedVendor {
            result = result.filter { $0.value.vendor == vendor }
        }

        return result
    }

    var filteredKeys: [String] {
        let keys = Array(filteredDevices.keys)

        return keys.sorted { key1, key2 in
            let device1 = filteredDevices[key1]!
            let device2 = filteredDevices[key2]!

            let comparison: Bool
            switch sortOption {
            case .hostname:
                comparison = device1.hostname < device2.hostname
            case .deviceType:
                let type1 = device1.deviceType ?? ""
                let type2 = device2.deviceType ?? ""
                comparison = type1 < type2
            case .vendor:
                let vendor1 = device1.vendor ?? ""
                let vendor2 = device2.vendor ?? ""
                comparison = vendor1 < vendor2
            case .ipAddress:
                let ip1 = device1.ips.sorted().first ?? ""
                let ip2 = device2.ips.sorted().first ?? ""
                comparison = ip1 < ip2
            case .lastSeen:
                // For now, use hostname as proxy for last seen
                comparison = device1.hostname < device2.hostname
            }

            return sortAscending ? comparison : !comparison
        }
    }

    // MARK: - Filter Options
    var availableDeviceTypes: [String] {
        Set(devices.values.compactMap { $0.deviceType }).sorted()
    }

    var availableVendors: [String] {
        Set(devices.values.compactMap { $0.vendor }).sorted()
    }

    // MARK: - Counts
    var deviceCount: Int { devices.count }
    var filteredDeviceCount: Int { filteredDevices.count }

    var onlineCount: Int { devices.values.filter { !$0.ips.isEmpty }.count }
    var filteredOnlineCount: Int { filteredDevices.values.filter { !$0.ips.isEmpty }.count }

    var serviceCount: Int {
        devices.values.reduce(0) { partial, device in
            let uniqueNames = Set(device.services.map { $0.displayName })
            return partial + uniqueNames.count
        }
    }

    var filteredServiceCount: Int {
        filteredDevices.values.reduce(0) { partial, device in
            let uniqueNames = Set(device.services.map { $0.displayName })
            return partial + uniqueNames.count
        }
    }

    // MARK: - Device Type Distribution
    var deviceTypeCounts: [(type: String, count: Int)] {
        let grouped = Dictionary(grouping: devices.values) { $0.deviceType ?? "Unknown" }
        return grouped.map { (type: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }
    }

    // MARK: - Vendor Distribution
    var vendorCounts: [(vendor: String, count: Int)] {
        let grouped = Dictionary(grouping: devices.values) { $0.vendor ?? "Unknown" }
        return grouped.map { (vendor: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }
    }

    // MARK: - Actions
    func clearFilters() {
        searchText = ""
        selectedDeviceType = nil
        selectedVendor = nil
        sortOption = .hostname
        sortAscending = true
    }

    func toggleSort() {
        sortAscending.toggle()
    }

    // MARK: - Sort Options
    enum SortOption: String, CaseIterable {
        case hostname = "Hostname"
        case deviceType = "Device Type"
        case vendor = "Vendor"
        case ipAddress = "IP Address"
        case lastSeen = "Last Seen"
    }
}