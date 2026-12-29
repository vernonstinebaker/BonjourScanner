import SwiftUI

private struct ChipColorRule: Sendable {
    let prefixes: [String]
    let red: Double
    let green: Double
    let blue: Double
    let opacity: Double
}

nonisolated private let chipColorRules: [ChipColorRule] = [
    .init(prefixes: ["ssh"], red: 176, green: 58, blue: 58, opacity: 1.0),
    .init(prefixes: ["https"], red: 37, green: 99, blue: 175, opacity: 1.0),
    .init(prefixes: ["http"], red: 37, green: 99, blue: 175, opacity: 0.78),
    .init(prefixes: ["dns"], red: 112, green: 72, blue: 176, opacity: 1.0),
    .init(prefixes: ["dhcp"], red: 112, green: 72, blue: 176, opacity: 0.78),
    .init(prefixes: ["smb", "time machine", "afp"], red: 184, green: 110, blue: 22, opacity: 1.0),
    .init(prefixes: ["airplay audio", "raop"], red: 16, green: 132, blue: 118, opacity: 0.78),
    .init(prefixes: ["airplay"], red: 16, green: 132, blue: 118, opacity: 1.0),
    .init(prefixes: ["homekit", "hap"], red: 178, green: 120, blue: 14, opacity: 1.0),
    .init(prefixes: ["printer", "ipp"], red: 92, green: 102, blue: 118, opacity: 1.0),
    .init(prefixes: ["mi ", "miio"], red: 196, green: 90, blue: 28, opacity: 1.0),
    .init(prefixes: ["chromecast", "googlecast"], red: 62, green: 116, blue: 182, opacity: 1.0),
    .init(prefixes: ["spotify"], red: 24, green: 138, blue: 68, opacity: 1.0),
    .init(prefixes: ["vnc", "rfb", "screen"], red: 132, green: 76, blue: 158, opacity: 1.0),
    .init(prefixes: ["companion"], red: 74, green: 112, blue: 142, opacity: 1.0),
    .init(prefixes: ["remote", "mediaremote"], red: 156, green: 68, blue: 112, opacity: 1.0),
    .init(prefixes: [":"], red: 86, green: 96, blue: 112, opacity: 1.0)
]

/// Maps normalized service pill labels to crisp, high-contrast semantic colors.
nonisolated public func serviceChipColor(for label: String) -> Color {
    let lower = label.lowercased()
    if let rule = chipColorRules.first(where: { rule in rule.prefixes.contains { lower.hasPrefix($0) } }) {
        return Color(red: rule.red / 255, green: rule.green / 255, blue: rule.blue / 255).opacity(rule.opacity)
    }
    return Color(red: 72 / 255, green: 92 / 255, blue: 112 / 255)
}
