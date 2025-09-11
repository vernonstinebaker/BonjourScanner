import Foundation

// MARK: - Interface Segregation: Focused Protocols

/// Protocol for reading device data
protocol DeviceReader {
    func getDevices() async -> [String: Device]
    func getDevice(key: String) async -> Device?
    func contains(key: String) async -> Bool
    func findDeviceByIP(_ ip: String) async -> (key: String, device: Device)?
}

/// Protocol for writing device data
protocol DeviceWriter {
    func updateDevice(key: String, device: Device) async
    func removeDevice(key: String) async
    func clear() async
}

/// Protocol for device queries
protocol DeviceQuery {
    func getDevices() async -> [String: Device]
    func getDevice(key: String) async -> Device?
    func contains(key: String) async -> Bool
    func findDeviceByIP(_ ip: String) async -> (key: String, device: Device)?
}

/// Combined protocol for full device repository access
protocol DeviceRepositoryProtocol: DeviceReader, DeviceWriter, DeviceQuery {}

struct DeviceRepository {
    actor Repository: DeviceRepositoryProtocol {
        private var devices: [String: Device] = [:]

        func getDevices() -> [String: Device] {
            devices
        }

        func updateDevice(key: String, device: Device) {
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

        func getDevice(key: String) -> Device? {
            devices[key]
        }

        func findDeviceByIP(_ ip: String) -> (key: String, device: Device)? {
            for (key, device) in devices {
                if device.ips.contains(ip) {
                    return (key, device)
                }
            }
            return nil
        }
    }
}