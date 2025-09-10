import Foundation

struct SnapshotStore {
    actor Store {
        private let fileURL: URL

        init(fileURL: URL) {
            self.fileURL = fileURL
        }

        func save(snapshot: Snapshot) async throws {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: fileURL)
        }

        func load() async throws -> Snapshot? {
            let data = try Data(contentsOf: fileURL)
            return try JSONDecoder().decode(Snapshot.self, from: data)
        }

        func clear() async throws {
            try FileManager.default.removeItem(at: fileURL)
        }
    }
}

struct Snapshot: Codable {
    let devices: [String: BonjourScanner.Device]
    let timestamp: Date
    let metadata: [String: String]
}