import Foundation

// MARK: - Interface Segregation: Focused Protocols

/// Protocol for reading device data
public protocol DeviceReader {
    func getDevices() async -> [String: Device]
    func getDevice(key: String) async -> Device?
    func contains(key: String) async -> Bool
    func findDeviceByIP(_ ip: String) async -> (key: String, device: Device)?
}

/// Protocol for writing device data
public protocol DeviceWriter {
    func updateDevice(key: String, device: Device) async
    func removeDevice(key: String) async
    func clear() async
}

/// Protocol for device queries
public protocol DeviceQuery {
    func getDevices() async -> [String: Device]
    func getDevice(key: String) async -> Device?
    func contains(key: String) async -> Bool
    func findDeviceByIP(_ ip: String) async -> (key: String, device: Device)?
}

/// Combined protocol for full device repository access
public protocol DeviceRepositoryProtocol: DeviceReader, DeviceWriter, DeviceQuery {}

public struct DeviceRepository {
    public actor Repository: DeviceRepositoryProtocol {
        private var devices: [String: Device] = [:]

        // Repository-scoped mutation stream (single producer) for downstream consumers
        nonisolated let mutations: AsyncStream<DeviceMutation>
        private nonisolated let continuationRef: MutationContinuationRef
        private struct MutationContinuationRef { let continuation: AsyncStream<DeviceMutation>.Continuation }

        public init() {
            var localContinuation: AsyncStream<DeviceMutation>.Continuation!
            self.mutations = AsyncStream<DeviceMutation> { continuation in
                localContinuation = continuation
            }
            self.continuationRef = MutationContinuationRef(continuation: localContinuation)
        }

        private func emit(_ mutation: DeviceMutation) {
            continuationRef.continuation.yield(mutation)
        }

        public func getDevices() async -> [String: Device] {
            devices
        }

        public func updateDevice(key: String, device: Device) async {
            let isCreate = devices[key] == nil
            devices[key] = device
            emit(isCreate ? .create(key: key, device: device) : .update(key: key, device: device))
        }

        public func removeDevice(key: String) async {
            devices.removeValue(forKey: key)
            emit(.remove(key: key))
        }

        public func clear() async {
            devices.removeAll()
            emit(.clear)
        }

        public func contains(key: String) async -> Bool {
            devices[key] != nil
        }

        public func getDevice(key: String) async -> Device? {
            devices[key]
        }

        public func findDeviceByIP(_ ip: String) async -> (key: String, device: Device)? {
            for (key, device) in devices {
                if device.ips.contains(ip) {
                    return (key, device)
                }
            }
            return nil
        }
    }
}
