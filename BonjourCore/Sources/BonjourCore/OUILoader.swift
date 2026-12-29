import Foundation

/// Provides OUI (Organizationally Unique Identifier) database loading and vendor lookup functionality.
/// Parses `oui.csv` once per process and provides thread-safe read-only access to vendor information.
final class OUILoader: Sendable {
    private static let sharedDatabase: [String: String] = loadOUIDatabase()

    private let ouiDict: [String: String]

    init() {
        ouiDict = Self.sharedDatabase
    }

    /// Load the OUI database from the bundled CSV file.
    private static func loadOUIDatabase() -> [String: String] {
        var url: URL?

        #if SWIFT_PACKAGE
        url = Bundle.module.url(forResource: "oui", withExtension: "csv")
        #else
        url = Bundle.main.url(forResource: "oui", withExtension: "csv")
        #endif

        if url == nil {
            let currentDirURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            let candidate = currentDirURL.appendingPathComponent("oui.csv")
            if FileManager.default.fileExists(atPath: candidate.path) {
                url = candidate
            } else if let exeURL = Bundle.main.executableURL {
                let exeDir = exeURL.deletingLastPathComponent()
                url = exeDir.appendingPathComponent("oui.csv")
            }
        }

        guard let finalURL = url, FileManager.default.fileExists(atPath: finalURL.path) else {
            return [:]
        }

        guard let content = try? String(contentsOf: finalURL, encoding: .utf8) else {
            return [:]
        }

        var tempDict: [String: String] = [:]
        tempDict.reserveCapacity(38_000)

        let lines = content.contains("\r\n")
            ? content.split(separator: "\r\n", omittingEmptySubsequences: true)
            : content.split(separator: "\n", omittingEmptySubsequences: true)

        for rawLine in lines {
            let cleanLine = rawLine.replacingOccurrences(of: "\r", with: "")
            if cleanLine.contains("Registry,Assignment,Organization Name") {
                continue
            }

            let parts = parseCSVLine(cleanLine)
            guard parts.count >= 3 else { continue }

            let oui = parts[1].uppercased()
            tempDict[oui] = parts[2]
        }

        return tempDict
    }

    /// Parse a CSV line with quoted fields.
    func parseCSVLine(_ line: String) -> [String] {
        Self.parseCSVLine(line)
    }

    private static func parseCSVLine(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false

        for char in line {
            switch char {
            case "\"":
                inQuotes.toggle()
            case ",":
                if !inQuotes {
                    result.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                    current = ""
                } else {
                    current.append(char)
                }
            default:
                current.append(char)
            }
        }

        result.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
        return result
    }

    /// Get vendor name for a given MAC address asynchronously.
    func getVendor(for mac: String, completion: @Sendable @escaping (String?) -> Void) {
        let oui = mac.replacingOccurrences(of: ":", with: "").prefix(6).uppercased()
        let vendor = ouiDict[oui]
        completion(vendor)
    }

    /// Synchronous vendor lookup (read-only immutable cache).
    func getVendorSync(for mac: String) -> String? {
        let oui = mac.replacingOccurrences(of: ":", with: "").prefix(6).uppercased()
        return ouiDict[oui]
    }

    /// Check if the OUI database has been loaded.
    var isLoaded: Bool { !ouiDict.isEmpty }

    /// Get the number of OUI entries loaded.
    var count: Int { ouiDict.count }
}
