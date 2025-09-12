import Foundation

/// Manages iCloud Key-Value Storage for offline device data persistence
class ICloudKeyValueStore {
    static let shared = ICloudKeyValueStore()

    private let store = NSUbiquitousKeyValueStore.default
    private var currentNetwork: String?
    private var devicesKey: String { "devices-\(currentNetwork ?? "unknown")" }
    private var lastSyncKey: String { "lastSync-\(currentNetwork ?? "unknown")" }

    private init() {
        // Listen for iCloud changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(ubiquitousKeyValueStoreDidChange),
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store
        )
        store.synchronize()
    }

    func setNetwork(_ network: String) {
        currentNetwork = network
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Device Data Persistence

    /// Saves devices to iCloud KV store
    func saveDevices(_ devices: [String: Device]) {
        do {
            let data = try JSONEncoder().encode(devices)
            store.set(data, forKey: devicesKey)
            store.set(Date(), forKey: lastSyncKey)
            store.synchronize()
        } catch {
            print("Failed to save devices to iCloud: \(error)")
        }
    }

    /// Loads devices from iCloud KV store
    func loadDevices() -> [String: Device]? {
        guard let data = store.data(forKey: devicesKey) else { return nil }
        do {
            let devices = try JSONDecoder().decode([String: Device].self, from: data)
            return devices
        } catch {
            print("Failed to load devices from iCloud: \(error)")
            return nil
        }
    }

    /// Checks if device data exists in iCloud without loading it
    func devicesExist() -> Bool {
        return store.object(forKey: devicesKey) != nil
    }

    /// Clears all device data from iCloud KV store
    func clearDevices() {
        store.removeObject(forKey: devicesKey)
        store.removeObject(forKey: lastSyncKey)
        store.synchronize()
    }

    /// Gets the last sync timestamp
    var lastSyncDate: Date? {
        store.object(forKey: lastSyncKey) as? Date
    }

    /// Checks if iCloud is available
    var isICloudAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    // MARK: - Sync Handling

    @objc private func ubiquitousKeyValueStoreDidChange(notification: Notification) {
        // Handle external changes from other devices
        guard let userInfo = notification.userInfo,
              let reason = userInfo[NSUbiquitousKeyValueStoreChangeReasonKey] as? NSNumber else { return }

        let reasonValue = reason.intValue
        if reasonValue == NSUbiquitousKeyValueStoreServerChange ||
           reasonValue == NSUbiquitousKeyValueStoreInitialSyncChange {
            // Data changed externally, notify observers
            NotificationCenter.default.post(
                name: .iCloudDevicesDidChange,
                object: nil
            )
        }
    }
}

// MARK: - Notifications
extension Notification.Name {
    static let iCloudDevicesDidChange = Notification.Name("iCloudDevicesDidChange")
}