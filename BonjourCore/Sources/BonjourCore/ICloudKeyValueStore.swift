import Foundation

/// Notification posted when iCloud-stored devices change
public extension Notification.Name {
    static let iCloudDevicesDidChange = Notification.Name("iCloudDevicesDidChange")
}

/// Simple wrapper around NSUbiquitousKeyValueStore for storing device snapshots per-network.
@MainActor
public final class ICloudKeyValueStore {
    public static let shared = ICloudKeyValueStore()

    private let store: NSUbiquitousKeyValueStore?
    private var networkKey: String = "unknown"

    /// Reflects whether iCloud is signed in and available for the current process.
    public var isICloudAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil && store != nil
    }

    public private(set) var lastSyncDate: Date?

    private init() {
        if FileManager.default.ubiquityIdentityToken != nil {
            let kvStore = NSUbiquitousKeyValueStore.default
            store = kvStore
            NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: kvStore,
                queue: .main
            ) { _ in
                Task { @MainActor in
                    ICloudKeyValueStore.shared.lastSyncDate = Date()
                    NotificationCenter.default.post(name: .iCloudDevicesDidChange, object: nil)
                }
            }
            _ = kvStore.synchronize()
        } else {
            store = nil
        }
    }

    public func setNetwork(_ network: String) {
        networkKey = network
    }

    @discardableResult
    public func synchronize() -> Bool {
        guard let store else { return false }
        let ok = store.synchronize()
        lastSyncDate = Date()
        return ok
    }

    private var devicesKey: String { "devices-\(networkKey)" }
    private var metadataKey: String { "devices-meta-\(networkKey)" }

    public func saveDevices(_ devices: [String: Device]) {
        guard let store else { return }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(devices)
            store.set(data, forKey: devicesKey)
            let meta: [String: Any] = ["savedAt": Date().timeIntervalSince1970]
            store.set(meta, forKey: metadataKey)
            lastSyncDate = Date()
            store.synchronize()
            NotificationCenter.default.post(name: .iCloudDevicesDidChange, object: nil)
        } catch {
            // Encoding errors are skipped; local SnapshotStore remains the fallback.
        }
    }

    public func loadDevices() -> [String: Device]? {
        guard let store, let data = store.object(forKey: devicesKey) as? Data else { return nil }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([String: Device].self, from: data)
        } catch {
            return nil
        }
    }

    public func devicesExist() -> Bool {
        store?.object(forKey: devicesKey) != nil
    }

    public func clearDevices() {
        guard let store else { return }
        store.removeObject(forKey: devicesKey)
        store.removeObject(forKey: metadataKey)
        lastSyncDate = Date()
        store.synchronize()
        NotificationCenter.default.post(name: .iCloudDevicesDidChange, object: nil)
    }
}
