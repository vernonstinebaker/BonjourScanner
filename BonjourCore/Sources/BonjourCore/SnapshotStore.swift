import Foundation

private struct SnapshotPayload: Codable, Sendable {
    let devices: [String: Device]
    let metadata: [String: String]
}

/// Async file I/O actor for device snapshots.
public actor SnapshotFileIO {
    private let snapshotURL: URL

    public init(url: URL) {
        snapshotURL = url
    }

    public func load() async throws -> [String: Device]? {
        try SnapshotCodec.load(from: snapshotURL)
    }

    public func save(devices: [String: Device], metadata: [String: String] = [:]) async throws {
        try SnapshotCodec.save(devices: devices, metadata: metadata, to: snapshotURL)
    }
}

private enum SnapshotCodec {
    static func save(devices: [String: Device], metadata: [String: String], to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(SnapshotPayload(devices: devices, metadata: metadata))
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        try data.write(to: url, options: .atomic)
    }

    static func load(from url: URL) throws -> [String: Device]? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return nil }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(SnapshotPayload.self, from: data)
        return payload.devices
    }
}

/// DeviceSnapshotStore provides basic save/load of device snapshots to disk.
/// Stored format: JSON { devices: [String: Device], metadata: [String: String] }
public enum DeviceSnapshotStore {
    public final class Store {
        private let snapshotURL: URL

        public init(url: URL? = nil) {
            if let url {
                snapshotURL = url
            } else {
                let fm = FileManager.default
                let baseDir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                    ?? fm.temporaryDirectory
                let dir = baseDir.appendingPathComponent("BonjourScanner", isDirectory: true)
                try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
                snapshotURL = dir.appendingPathComponent("devices_snapshot.json")
            }
        }

        public func save(devices: [String: Device], metadata: [String: String] = [:]) throws {
            try SnapshotCodec.save(devices: devices, metadata: metadata, to: snapshotURL)
        }

        public func load() throws -> [String: Device]? {
            try SnapshotCodec.load(from: snapshotURL)
        }

        public func makeIOActor() -> SnapshotFileIO {
            SnapshotFileIO(url: snapshotURL)
        }
    }
}
