import Foundation

struct DeviceRepository {
    actor Repository {
        private var devices: [String: BonjourScanner.Device] = [:]

        func getDevices() -> [String: BonjourScanner.Device] {
            devices
        }

        func updateDevice(key: String, device: BonjourScanner.Device) {
            devices[key] = device
        }

        func removeDevice(key: String) {
            devices.removeValue(forKey: key)
        }

        func clear() {
            devices.removeAll()
        }

        func contains(key: String) -> Bool {
            devices[key] != nil
        }

        func getDevice(key: String) -> BonjourScanner.Device? {
            devices[key]
        }
    }
}