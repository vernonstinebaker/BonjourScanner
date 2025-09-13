//
//  OfflineDataManager.swift
//  BonjourScanner
//
//  Handles offline data persistence and management
//

import Foundation

#if false
class OfflineDataManager {
    private let deviceStore: DeviceStore
    private let persistenceService: PersistenceService
    private let loggingCoordinator: LoggingCoordinator
    private var offlineSaveTimer: Timer?

    init(deviceStore: DeviceStore,
         persistenceService: PersistenceService,
         loggingCoordinator: LoggingCoordinator) {
        self.deviceStore = deviceStore
        self.persistenceService = persistenceService
        self.loggingCoordinator = loggingCoordinator
    }

    /// Save current devices to offline storage
    func saveOfflineData(devices: [String: Device]) {
        Task {
            let iCloudStore = ICloudKeyValueStore.shared

            // Save to iCloud if available
            if iCloudStore.isICloudAvailable {
                iCloudStore.saveDevices(devices)
            }

            // Always save to local storage as fallback
            do {
                let data = try JSONEncoder().encode(devices)
                UserDefaults.standard.set(data, forKey: "localDevices")
            } catch {
                loggingCoordinator.log("Failed to save to local storage: \(error)")
            }
        }
    }

    /// Enable offline mode with periodic saves
    func enableOfflineMode(updateHandler: @Sendable @escaping () -> Void) {
        // Start periodic saves
        offlineSaveTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            // Save every 5 minutes
            Task { @MainActor in
                // Get current devices and save them
                let currentDevices = self?.deviceStore.devices ?? [:]
                self?.saveOfflineData(devices: currentDevices)
                updateHandler()
            }
        }
    }

    /// Disable offline mode
    func disableOfflineMode() {
        offlineSaveTimer?.invalidate()
        offlineSaveTimer = nil
    }

    /// Merges offline devices with current devices, preserving firstSeen dates
    func mergeOfflineDevices(_ offlineDevices: [String: Device], currentDevices: [String: Device]) async -> [String: Device] {
        var mergedDevices = currentDevices

        for (key, offlineDevice) in offlineDevices {
            if let liveDevice = mergedDevices[key] {
                // Merge live device with offline data, preserving firstSeen
                var mergedDevice = liveDevice
                if mergedDevice.firstSeen == nil {
                    mergedDevice.firstSeen = offlineDevice.firstSeen
                }
                // Keep live device's lastSeen as it's more recent
                mergedDevices[key] = mergedDevice
            } else {
                // Add offline device if not present live
                mergedDevices[key] = offlineDevice
            }
        }

        return mergedDevices
    }

    /// Load offline devices from storage
    func loadOfflineDevices() -> [String: Device]? {
        let iCloudStore = ICloudKeyValueStore.shared

        // Try iCloud first
        if iCloudStore.isICloudAvailable {
            return iCloudStore.loadDevices()
        }

        // Fallback to local storage
        if let data = UserDefaults.standard.data(forKey: "localDevices") {
            do {
                return try JSONDecoder().decode([String: Device].self, from: data)
            } catch {
                loggingCoordinator.log("Failed to load from local storage: \(error)")
            }
        }

        return nil
    }
}
#endif
