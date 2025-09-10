import Foundation

class DevicesViewModel: ObservableObject {
    @Published var scanner: BonjourScanner

    init(scanner: BonjourScanner) {
        self.scanner = scanner
    }

    var devices: [String: BonjourScanner.Device] { scanner.devices }

    var filteredKeys: [String] {
        let keys = Array(devices.keys)
        // For now, no search, just sorted
        return keys.sorted()
    }

    var deviceCount: Int { devices.count }

    var onlineCount: Int { devices.values.filter { !$0.ips.isEmpty }.count }

    var serviceCount: Int {
        devices.values.reduce(0) { partial, device in
            let uniqueNames = Set(device.services.map { $0.displayName })
            return partial + uniqueNames.count
        }
    }
}