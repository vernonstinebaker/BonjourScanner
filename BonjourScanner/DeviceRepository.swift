import Foundation

struct DeviceRepository {
    actor Repository {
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