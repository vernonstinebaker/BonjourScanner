// PersistenceService.swift
// Handles device persistence operations

import Foundation

/// Service for managing device persistence and snapshots
class PersistenceService {
    private let snapshotStore: SnapshotStore.Store
    private let repository: DeviceRepository.Repository

    init(snapshotStore: SnapshotStore.Store, repository: DeviceRepository.Repository) {
        self.snapshotStore = snapshotStore
        self.repository = repository
    }

    /// Saves current devices to a snapshot with optional metadata
    func saveSnapshot(metadata: [String: String] = [:]) async throws {
        let currentDevices = await repository.getDevices()
        try snapshotStore.save(devices: currentDevices, metadata: metadata)
    }

    /// Loads devices from snapshot and updates the repository
    func loadSnapshot() async throws {
        guard let loadedDevices = try snapshotStore.load() else {
            return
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