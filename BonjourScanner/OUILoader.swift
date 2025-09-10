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
                let parts = line.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: true)
                guard parts.count == 2 else { continue }

                let oui = parts[0].replacingOccurrences(of: "-", with: "").lowercased()
                let vendor = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                tempDict[oui] = vendor
            }

            // Atomic update of the dictionary
            queue.async(flags: .barrier) {
                self.ouiDict = tempDict
            }
        } catch {
            print("Failed to load OUI database: \(error)")
        }
    }

    /// Get vendor name for a given MAC address
    /// - Parameter mac: MAC address string
    /// - Returns: Vendor name if found, nil otherwise
    func getVendor(for mac: String) -> String? {
        let oui = mac.prefix(8).replacingOccurrences(of: ":", with: "").lowercased()
        return queue.sync {
            ouiDict[oui]
        }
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