import Foundation

/// Provides OUI (Organizationally Unique Identifier) database loading and vendor lookup functionality.
/// Parses oui.csv file and provides thread-safe access to vendor information.
final class OUILoader {
    private var ouiDict: [String: String] = [:]
    private let queue = DispatchQueue(label: "OUILoader.queue", attributes: .concurrent)

    init() {
        loadOUIDatabase()
    }

    /// Load the OUI database from the bundled CSV file
    private func loadOUIDatabase() {
        guard let url = Bundle.main.url(forResource: "oui", withExtension: "csv") else {
            print("OUI database not found")
            return
        }

        do {
            let content = try String(contentsOf: url, encoding: .utf8)
            var tempDict: [String: String] = [:]

            for line in content.split(separator: "\n", omittingEmptySubsequences: true) {
                // Skip header line
                if line.contains("Registry,Assignment,Organization Name") { continue }

                // Parse CSV line with quoted fields
                let parts = parseCSVLine(String(line))
                guard parts.count >= 3 else { continue }

                // parts[0] = Registry (e.g., "MA-L")
                // parts[1] = Assignment (e.g., "286FB9") - this is the OUI we want
                // parts[2] = Organization Name
                let oui = parts[1].uppercased() // OUI should be uppercase
                let vendor = parts[2]
                tempDict[oui] = vendor
            }

            // Atomic update of the dictionary
            queue.async(flags: .barrier) {
                self.ouiDict = tempDict
                print("DEBUG: Loaded \(tempDict.count) OUI entries from database")
            }
        } catch {
            print("Failed to load OUI database: \(error)")
        }
    }

    /// Parse a CSV line with quoted fields
    private func parseCSVLine(_ line: String) -> [String] {
        // Very simple CSV parser - split on commas and clean up quotes
        let parts = line.split(separator: ",", omittingEmptySubsequences: false)
        return parts.map { part in
            var cleaned = String(part)
            // Remove surrounding quotes if present
            if cleaned.hasPrefix("\"") && cleaned.hasSuffix("\"") {
                cleaned = String(cleaned.dropFirst().dropLast())
            }
            // Replace double quotes with single quotes
            cleaned = cleaned.replacingOccurrences(of: "\"\"", with: "\"")
            return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// Get vendor name for a given MAC address
    /// - Parameter mac: MAC address string
    /// - Returns: Vendor name if found, nil otherwise
    func getVendor(for mac: String) -> String? {
        // OUI is first 6 characters, uppercase, no colons
        let oui = mac.prefix(6).replacingOccurrences(of: ":", with: "").uppercased()
        let vendor = queue.sync {
            ouiDict[oui]
        }
        print("DEBUG: OUI lookup for MAC '\(mac)' -> OUI '\(oui)' -> Vendor: '\(vendor ?? "NOT FOUND")'")
        return vendor
    }

    /// Check if the OUI database has been loaded
    var isLoaded: Bool {
        queue.sync {
            !ouiDict.isEmpty
        }
    }

    /// Get the number of OUI entries loaded
    var count: Int {
        queue.sync {
            ouiDict.count
        }
    }
}