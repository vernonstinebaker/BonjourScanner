import Foundation

/// Notification posted when iCloud-stored devices change
extension Notification.Name {
    static let iCloudDevicesDidChange = Notification.Name("iCloudDevicesDidChange")
}

/// Simple wrapper around NSUbiquitousKeyValueStore for storing device snapshots per-network.
final class ICloudKeyValueStore {
    static let shared = ICloudKeyValueStore()

    private let store = NSUbiquitousKeyValueStore.default
    private var networkKey: String = "unknown"

    // Exposed for UI
    var isICloudAvailable: Bool { true } // Assume available when entitlements are present
    private(set) var lastSyncDate: Date? = nil

    private init() {
        NotificationCenter.default.addObserver(
            forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store,
            queue: .main
        ) { _ in
            Task { @MainActor in
                self.lastSyncDate = Date()
                NotificationCenter.default.post(name: .iCloudDevicesDidChange, object: nil)
            }
        }
        _ = store.synchronize()
    }

    func setNetwork(_ network: String) { self.networkKey = network }

    @discardableResult
    func synchronize() -> Bool {
        let ok = store.synchronize()
        Task { @MainActor in self.lastSyncDate = Date() }
        return ok
    }

    private var devicesKey: String { "devices-\(networkKey)" }
    private var metadataKey: String { "devices-meta-\(networkKey)" }

    func saveDevices(_ devices: [String: Device]) {
        do {
            let encoder = JSONEncoder()
            if #available(macOS 13.0, iOS 16.0, *) { encoder.dateEncodingStrategy = .iso8601 }
            let data = try encoder.encode(devices)
            store.set(data, forKey: devicesKey)
            let meta: [String: Any] = ["savedAt": Date().timeIntervalSince1970]
            store.set(meta, forKey: metadataKey)
            Task { @MainActor in self.lastSyncDate = Date() }
            store.synchronize()
            NotificationCenter.default.post(name: .iCloudDevicesDidChange, object: nil)
        } catch { /* ignore */ }
    }

    func loadDevices() -> [String: Device]? {
        guard let data = store.object(forKey: devicesKey) as? Data else { return nil }
        do {
            let decoder = JSONDecoder()
            if #available(macOS 13.0, iOS 16.0, *) { decoder.dateDecodingStrategy = .iso8601 }
            return try decoder.decode([String: Device].self, from: data)
        } catch { return nil }
    }

    func devicesExist() -> Bool { store.object(forKey: devicesKey) != nil }

    func clearDevices() {
        store.removeObject(forKey: devicesKey)
        store.removeObject(forKey: metadataKey)
        Task { @MainActor in self.lastSyncDate = Date() }
        store.synchronize()
        NotificationCenter.default.post(name: .iCloudDevicesDidChange, object: nil)
    }
}
