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

        // Repository-scoped mutation stream (single producer) for downstream consumers
        nonisolated let mutations: AsyncStream<DeviceMutation>
        private nonisolated let continuationRef: MutationContinuationRef
        private struct MutationContinuationRef { let continuation: AsyncStream<DeviceMutation>.Continuation }

        init() {
            var localContinuation: AsyncStream<DeviceMutation>.Continuation!
            self.mutations = AsyncStream<DeviceMutation> { continuation in
                localContinuation = continuation
            }
            self.continuationRef = MutationContinuationRef(continuation: localContinuation)
        }

        private func emit(_ mutation: DeviceMutation) {
            continuationRef.continuation.yield(mutation)
        }

        func getDevices() -> [String: Device] {
            devices
        }

        func updateDevice(key: String, device: Device) {
            let isCreate = devices[key] == nil
            devices[key] = device
            emit(isCreate ? .create(key: key, device: device) : .update(key: key, device: device))
        }

        func removeDevice(key: String) {
            devices.removeValue(forKey: key)
            emit(.remove(key: key))
        }

        func clear() {
            devices.removeAll()
            emit(.clear)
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