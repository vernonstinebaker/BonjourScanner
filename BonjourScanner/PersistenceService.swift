// PersistenceService.swift
// Handles device persistence operations

import Foundation

// MARK: - Interface Segregation: Persistence Protocols

/// Protocol for saving device data
protocol DevicePersistenceSaver {
    func saveSnapshot(metadata: [String: String]) async throws
}

/// Protocol for loading device data
protocol DevicePersistenceLoader {
    func loadSnapshot() async throws
}

/// Protocol for querying persistence state
protocol DevicePersistenceQuery {
    func getSnapshotDeviceCount() async -> Int
}

/// Combined protocol for full persistence service
protocol DevicePersistenceServiceProtocol: DevicePersistenceSaver, DevicePersistenceLoader, DevicePersistenceQuery {}

/// Service for managing device persistence and snapshots
class PersistenceService: DevicePersistenceServiceProtocol {
    private let snapshotStore: SnapshotStore.Store
    private let repository: DeviceReader & DeviceWriter

    init(snapshotStore: SnapshotStore.Store, repository: DeviceRepository.Repository) {
        self.snapshotStore = snapshotStore
        self.repository = repository
    }

    /// Saves current devices to a snapshot with optional metadata
    func saveSnapshot(metadata: [String: String] = [:]) async throws {
        let currentDevices = await repository.getDevices()
        do {
            try snapshotStore.save(devices: currentDevices, metadata: metadata)
        } catch let error as BonjourScannerError {
            throw error
        } catch {
            throw BonjourScannerError.snapshotSaveFailed(reason: error.localizedDescription)
        }
    }

    /// Loads devices from snapshot and updates the repository
    func loadSnapshot() async throws {
        let loadedDevices: [String: Device]
        do {
            guard let devices = try snapshotStore.load() else {
                return
            }
            loadedDevices = devices
        } catch let error as BonjourScannerError {
            throw error
        } catch {
            throw BonjourScannerError.snapshotLoadFailed(reason: error.localizedDescription)
        }

        // Clear current devices and load from snapshot
        await repository.clear()
        for (key, device) in loadedDevices {
            await repository.updateDevice(key: key, device: device)
        }
    }

    /// Gets the count of devices that would be saved in a snapshot
    func getSnapshotDeviceCount() async -> Int {
        let devices = await repository.getDevices()
        return devices.count
    }
}