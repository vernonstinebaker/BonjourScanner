// DeviceSnapshotStore.swift
// Provides basic save/load of device snapshots to disk

import Foundation

// Removed global payload struct to avoid unintended global actor isolation

// File-scope helpers removed; logic inlined to avoid actor isolation issues.

/// DeviceSnapshotStore provides basic save/load of device snapshots to disk.
/// Stored format: JSON { devices: [String: Device], metadata: [String: String] }
public enum DeviceSnapshotStore {
    public final class Store {
        private let snapshotURL: URL

        public init(url: URL? = nil) {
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
        public func save(devices: [String: Device], metadata: [String: String] = [:]) throws {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted]
            encoder.dateEncodingStrategy = .iso8601
            struct EncodableSnapshot: Codable { let devices: [String: Device]; let metadata: [String: String] }
            let data = try encoder.encode(EncodableSnapshot(devices: devices, metadata: metadata))
            let fm = FileManager.default
            let dir = snapshotURL.deletingLastPathComponent()
            if !fm.fileExists(atPath: dir.path) {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            try data.write(to: snapshotURL, options: .atomic)
        }

        public func load() throws -> [String: Device]? {
            let fm = FileManager.default
            guard fm.fileExists(atPath: snapshotURL.path) else { return nil }
            let data = try Data(contentsOf: snapshotURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            struct DecodableSnapshot: Codable { let devices: [String: Device]; let metadata: [String: String] }
            let payload = try decoder.decode(DecodableSnapshot.self, from: data)
            return payload.devices
        }

        // MARK: - Async I/O Actor
        public actor IO {
            private let snapshotURL: URL
            public init(url: URL) { self.snapshotURL = url }
            public func load() async throws -> [String: Device]? {
                let fm = FileManager.default
                guard fm.fileExists(atPath: snapshotURL.path) else { return nil }
                let data = try Data(contentsOf: snapshotURL)
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                struct DecodableSnapshot: Codable { let devices: [String: Device]; let metadata: [String: String] }
                let payload = try decoder.decode(DecodableSnapshot.self, from: data)
                return payload.devices
            }
            public func save(devices: [String: Device], metadata: [String: String] = [:]) async throws {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted]
                encoder.dateEncodingStrategy = .iso8601
                struct EncodableSnapshot: Codable { let devices: [String: Device]; let metadata: [String: String] }
                let data = try encoder.encode(EncodableSnapshot(devices: devices, metadata: metadata))
                let fm = FileManager.default
                let dir = snapshotURL.deletingLastPathComponent()
                if !fm.fileExists(atPath: dir.path) {
                    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                }
                try data.write(to: snapshotURL, options: .atomic)
            }
        }

        public func makeIOActor() -> IO { IO(url: snapshotURL) }
    }
 }
