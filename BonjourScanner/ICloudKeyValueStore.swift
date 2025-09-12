import Foundation

/// Manages iCloud Key-Value Storage for offline device data persistence
class ICloudKeyValueStore {
    static let shared = ICloudKeyValueStore()

    private let store = NSUbiquitousKeyValueStore.default
    private var _currentNetwork: String?
    private var devicesKey: String { "devices-\(_currentNetwork ?? "unknown")" }
    private var lastSyncKey: String { "lastSync-\(_currentNetwork ?? "unknown")" }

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
        _currentNetwork = network
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Device Data Persistence

    /// Saves devices to iCloud KV store
    func saveDevices(_ devices: [String: Device]) {
        print("DEBUG: ICloudKeyValueStore.saveDevices() - Attempting to save \(devices.count) devices")
        print("DEBUG: Current network: \(_currentNetwork ?? "not set")")
        print("DEBUG: Devices key: \(devicesKey)")
        print("DEBUG: iCloud available: \(isICloudAvailable)")

        do {
            let data = try JSONEncoder().encode(devices)
            print("DEBUG: Successfully encoded \(devices.count) devices to JSON (\(data.count) bytes)")
            store.set(data, forKey: devicesKey)
            store.set(Date(), forKey: lastSyncKey)
            let syncResult = store.synchronize()
            print("DEBUG: KV store synchronize result: \(syncResult)")
            print("DEBUG: Successfully saved devices to iCloud")
        } catch {
            print("DEBUG: Failed to save devices to iCloud: \(error)")
            if let encodingError = error as? EncodingError {
                print("DEBUG: Encoding error details: \(encodingError)")
            }
        }
    }

    /// Loads devices from iCloud KV store
    func loadDevices() -> [String: Device]? {
        print("DEBUG: ICloudKeyValueStore.loadDevices() - Attempting to load devices")
        print("DEBUG: Current network: \(_currentNetwork ?? "not set")")
        print("DEBUG: Devices key: \(devicesKey)")
        print("DEBUG: iCloud available: \(isICloudAvailable)")

        guard let data = store.data(forKey: devicesKey) else {
            print("DEBUG: No data found for key: \(devicesKey)")
            return nil
        }

        print("DEBUG: Found data for key \(devicesKey) (\(data.count) bytes)")

        do {
            let devices = try JSONDecoder().decode([String: Device].self, from: data)
            print("DEBUG: Successfully decoded \(devices.count) devices from iCloud")
            return devices
        } catch {
            print("DEBUG: Failed to load devices from iCloud: \(error)")
            if let decodingError = error as? DecodingError {
                print("DEBUG: Decoding error details: \(decodingError)")
            }
            return nil
        }
    }

    /// Checks if device data exists in iCloud without loading it
    func devicesExist() -> Bool {
        let exists = store.object(forKey: devicesKey) != nil
        print("DEBUG: ICloudKeyValueStore.devicesExist() - Key: \(devicesKey), Exists: \(exists)")
        return exists
    }

    /// Clears all device data from iCloud KV store
    func clearDevices() {
        store.removeObject(forKey: devicesKey)
        store.removeObject(forKey: lastSyncKey)
        store.synchronize()
    }

    /// Manually synchronize with iCloud to get latest data
    func synchronize() {
        store.synchronize()
    }

    /// Gets the last sync timestamp
    var lastSyncDate: Date? {
        store.object(forKey: lastSyncKey) as? Date
    }

    /// Checks if iCloud is available
    var isICloudAvailable: Bool {
        let available = FileManager.default.ubiquityIdentityToken != nil
        print("DEBUG: ICloudKeyValueStore.isICloudAvailable - Available: \(available)")
        return available
    }

    /// Gets the current network identifier
    var currentNetwork: String? {
        return _currentNetwork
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