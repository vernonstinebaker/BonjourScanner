// DeviceSnapshotStore.swift
// Provides basic save/load of device snapshots to disk

import Foundation

// File-scope payload to avoid MainActor isolation on nested types
private struct DeviceSnapshotPayload: Codable {
    let devices: [String: Device]
    let metadata: [String: String]
}

// File-scope helpers to perform blocking I/O off the main actor
private func writeSnapshot(to url: URL, devices: [String: Device], metadata: [String: String]) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted]
    encoder.dateEncodingStrategy = .iso8601
    let payload = DeviceSnapshotPayload(devices: devices, metadata: metadata)
    let data = try encoder.encode(payload)

    let fm = FileManager.default
    let dir = url.deletingLastPathComponent()
    if !fm.fileExists(atPath: dir.path) {
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    try data.write(to: url, options: .atomic)
}

private func readSnapshot(from url: URL) throws -> [String: Device]? {
    let fm = FileManager.default
    guard fm.fileExists(atPath: url.path) else { return nil }
    let data = try Data(contentsOf: url)
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    let payload = try decoder.decode(DeviceSnapshotPayload.self, from: data)
    return payload.devices
}

/// DeviceSnapshotStore provides basic save/load of device snapshots to disk.
/// Stored format: JSON { devices: [String: Device], metadata: [String: String] }
enum DeviceSnapshotStore {
    final class Store {
        private let snapshotURL: URL

        init(url: URL? = nil) {
            if let url = url {
                self.snapshotURL = url
            } else {
                let fm = FileManager.default
                let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
                let dir = appSupport.appendingPathComponent("BonjourScanner", isDirectory: true)
                try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
                self.snapshotURL = dir.appendingPathComponent("devices_snapshot.json")
            }
        }

        // MARK: - Sync APIs (run on caller's actor, typically MainActor)
        func save(devices: [String: Device], metadata: [String: String] = [:]) throws {
            try writeSnapshot(to: snapshotURL, devices: devices, metadata: metadata)
        }

        func load() throws -> [String: Device]? {
            try readSnapshot(from: snapshotURL)
        }

        // MARK: - Async wrappers (off-main I/O)
        func saveAsync(devices: [String: Device], metadata: [String: String] = [:]) async throws {
            let url = snapshotURL // capture on MainActor, then hop to background
            try await withCheckedThrowingContinuation { cont in
                DispatchQueue.global(qos: .utility).async {
                    do { try writeSnapshot(to: url, devices: devices, metadata: metadata); cont.resume() }
                    catch { cont.resume(throwing: error) }
                }
            }
        }

        func loadAsync() async throws -> [String: Device]? {
            let url = snapshotURL
            return try await withCheckedThrowingContinuation { cont in
                DispatchQueue.global(qos: .utility).async {
                    do { let result = try readSnapshot(from: url); cont.resume(returning: result) }
                    catch { cont.resume(throwing: error) }
                }
            }
        }
    }
}
