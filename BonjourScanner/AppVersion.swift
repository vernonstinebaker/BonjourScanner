import Foundation

/// Reads the fleet-standard version metadata stamped by the `Inject Git Version` build phase.
nonisolated struct AppVersion: Equatable, Sendable {
    let shortVersion: String
    let buildNumber: String
    let gitCommit: String

    /// Formatted display string matching fleet convention, e.g. `2026.12.29 (2026122901, 7399586)`.
    var displayString: String {
        "\(shortVersion) (\(buildNumber), \(gitCommit))"
    }

    init(infoDictionary: [String: Any]?) {
        let dict = infoDictionary ?? [:]
        shortVersion = (dict["CFBundleShortVersionString"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "dev"
        buildNumber = (dict["CFBundleVersion"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "0"
        gitCommit = (dict["GitCommit"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "unknown"
    }

    static var current: AppVersion {
        AppVersion(infoDictionary: Bundle.main.infoDictionary)
    }
}
