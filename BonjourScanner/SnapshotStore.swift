import Foundation

struct SnapshotStore {
    class Store {
        private let fileURL: URL

        init(fileURL: URL) {
            self.fileURL = fileURL
        }

        func save(devices: [String: Device], metadata: [String: String] = [:]) throws {
            let snapshot = SnapshotData(
                devices: devices.mapValues { device in
                    DeviceData(
                        hostname: device.hostname,
                        ips: Array(device.ips),
                        services: Array(device.services.map { service in
                            ServiceData(name: service.name, port: service.port, type: service.type)
                        }),
                        mac: device.mac,
                        vendor: device.vendor,
                        deviceType: device.deviceType,
                        modelHint: device.modelHint,
                        deviceTypeConfidence: device.deviceTypeConfidence.rawValue,
                        classificationReason: device.classificationReason,
                        firstSeen: device.firstSeen,
                        lastSeen: device.lastSeen,
                        discoveryMethod: device.discoveryMethod?.rawValue
                    )
                },
                timestamp: Date(),
                metadata: metadata
            )

            let encoder = JSONEncoder()
            let data = try encoder.encode(snapshot)
            try data.write(to: fileURL)
        }

        func load() throws -> [String: Device]? {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            let snapshot = try decoder.decode(SnapshotData.self, from: data)

            return snapshot.devices.mapValues { deviceData in
                Device(
                    hostname: deviceData.hostname,
                    ips: Set(deviceData.ips),
                    services: Set(deviceData.services.map { serviceData in
                        ServiceInfo(name: serviceData.name, port: serviceData.port, type: serviceData.type)
                    }),
                    mac: deviceData.mac,
                    vendor: deviceData.vendor,
                    deviceType: deviceData.deviceType,
                    modelHint: deviceData.modelHint,
                    deviceTypeConfidence: DeviceTypeConfidence(rawValue: deviceData.deviceTypeConfidence) ?? .unknown,
                    classificationReason: deviceData.classificationReason,
                    firstSeen: deviceData.firstSeen,
                    lastSeen: deviceData.lastSeen,
                    discoveryMethod: deviceData.discoveryMethod != nil ? DiscoveryMethod(rawValue: deviceData.discoveryMethod!) : nil
                )
            }
        }

        func clear() throws {
            try FileManager.default.removeItem(at: fileURL)
        }
    }

    private struct SnapshotData: Codable {
        let devices: [String: DeviceData]
        let timestamp: Date
        let metadata: [String: String]
    }

    private struct DeviceData: Codable {
        let hostname: String
        let ips: [String]
        let services: [ServiceData]
        let mac: String?
        let vendor: String?
        let deviceType: String?
        let modelHint: String?
        let deviceTypeConfidence: Int
        let classificationReason: String?
        let firstSeen: Date?
        let lastSeen: Date?
        let discoveryMethod: String?
    }

    private struct ServiceData: Codable {
        let name: String
        let port: Int
        let type: String
    }
}