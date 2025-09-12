import Foundation

/// Provides OUI (Organizationally Unique Identifier) database loading and vendor lookup functionality.
/// Parses oui.csv file and provides thread-safe access to vendor information.
final class OUILoader {
    private var ouiDict: [String: String] = [:]
    private let queue = DispatchQueue(label: "OUILoader.queue") // Serial queue for thread safety

    init() {
        loadOUIDatabase()
    }

    /// Load the OUI database from the bundled CSV file
    private func loadOUIDatabase() {
        var url: URL?

        // First try to load from app bundle (for production builds)
        url = Bundle.main.url(forResource: "oui", withExtension: "csv")

        // If not found in bundle, try to load from current directory (for development)
        if url == nil {
            let currentDirURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            url = currentDirURL.appendingPathComponent("oui.csv")

            // If still not found, try relative to the executable
            if !FileManager.default.fileExists(atPath: url!.path) {
                if let exeURL = Bundle.main.executableURL {
                    let exeDir = exeURL.deletingLastPathComponent()
                    url = exeDir.appendingPathComponent("oui.csv")
                }
            }
        }

        guard let finalURL = url, FileManager.default.fileExists(atPath: finalURL.path) else {
            return
        }

        do {
            let content = try String(contentsOf: finalURL, encoding: .utf8)
            var tempDict: [String: String] = [:]

            // Try splitting on \r\n first (Windows line endings), then on \n
            var lines: [String]
            if content.contains("\r\n") {
                lines = content.split(separator: "\r\n", omittingEmptySubsequences: true).map { String($0) }
            } else {
                lines = content.split(separator: "\n", omittingEmptySubsequences: true).map { String($0) }
            }

            for line in lines {
                // Clean the line by removing carriage returns
                let cleanLine = line.replacingOccurrences(of: "\r", with: "")

                // Skip header line
                if cleanLine.contains("Registry,Assignment,Organization Name") {
                    continue
                }

                // Parse CSV line with quoted fields
                let parts = parseCSVLine(cleanLine)
                guard parts.count >= 3 else { continue }

                // parts[0] = Registry (e.g., "MA-L")
                // parts[1] = Assignment (e.g., "286FB9") - this is the OUI we want
                // parts[2] = Organization Name
                let oui = parts[1].uppercased() // OUI should be uppercase
                let vendor = parts[2]
                tempDict[oui] = vendor
            }

            // Atomic update of the dictionary through the queue
            let finalDict = tempDict
            queue.sync {
                self.ouiDict = finalDict
            }
        } catch {
            // Silently fail
        }
    }

    /// Parse a CSV line with quoted fields
    func parseCSVLine(_ line: String) -> [String] {
        // Simple CSV parsing - split on commas but handle quotes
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

        // Add the last field
        result.append(current.trimmingCharacters(in: .whitespacesAndNewlines))

        return result
    }

    /// Get vendor name for a given MAC address
    /// - Parameter mac: MAC address string
    /// - Parameter completion: Completion handler called with vendor name or nil
    func getVendor(for mac: String, completion: @Sendable @escaping (String?) -> Void) {
        // OUI is first 6 characters of MAC with colons removed, then uppercase
        let oui = mac.replacingOccurrences(of: ":", with: "").prefix(6).uppercased()

        // Use serial queue for thread-safe access
        queue.async { [weak self] in
            guard let self = self else { return }
            // Capture ouiDict values to avoid MainActor isolation issues
            let ouiDict = self.ouiDict
            let vendor = ouiDict[oui]
            let totalCount = ouiDict.count

            print("DEBUG: OUI lookup - MAC: '\(mac)' -> OUI: '\(oui)' -> Vendor: '\(vendor ?? "NOT FOUND")' (Total OUIs loaded: \(totalCount))")
            completion(vendor)
        }
    }

    /// Synchronous version for backward compatibility (use with caution)
    /// - Parameter mac: MAC address string
    /// - Returns: Vendor name if found, nil otherwise
    func getVendorSync(for mac: String) -> String? {
        // OUI is first 6 characters of MAC with colons removed, then uppercase
        let oui = mac.replacingOccurrences(of: ":", with: "").prefix(6).uppercased()

        var vendor: String?
        var totalCount: Int = 0

        // Use serial queue for thread-safe access
        queue.sync {
            vendor = ouiDict[oui]
            totalCount = ouiDict.count
        }

        print("DEBUG: OUI lookup - MAC: '\(mac)' -> OUI: '\(oui)' -> Vendor: '\(vendor ?? "NOT FOUND")' (Total OUIs loaded: \(totalCount))")
        return vendor
    }

    /// Check if the OUI database has been loaded
    var isLoaded: Bool {
        var result = false
        queue.sync {
            result = !ouiDict.isEmpty
        }
        return result
    }

    /// Get the number of OUI entries loaded
    var count: Int {
        var result = 0
        queue.sync {
            result = ouiDict.count
        }
        return result
    }
}