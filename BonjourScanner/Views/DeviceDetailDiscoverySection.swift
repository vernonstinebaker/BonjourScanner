import BonjourCore
import SwiftUI

struct DeviceDetailDiscoverySection: View {
    let device: Device

    var body: some View {
        SettingsSectionCard(icon: "clock", title: "Discovery") {
            VStack(alignment: .leading, spacing: 8) {
                if let discoveryMethod = device.discoveryMethod {
                    detailRow(label: "Method", value: discoveryMethod.rawValue)
                }
                if let firstSeen = device.firstSeen {
                    detailRow(
                        label: "First Seen",
                        value: firstSeen.formatted(date: .abbreviated, time: .shortened)
                    )
                }
                if let lastSeen = device.lastSeen {
                    detailRow(
                        label: "Last Seen",
                        value: "\(lastSeen.formatted(date: .abbreviated, time: .shortened)) " +
                            "(\(lastSeen.formatted(.relative(presentation: .named))))"
                    )
                }
                if let modelHint = device.modelHint, !modelHint.isEmpty {
                    detailRow(label: "Model Hint", value: modelHint, monospaced: true)
                }
            }
        }
    }

    private func detailRow(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(monospaced ? .system(.subheadline, design: .monospaced) : .subheadline)
                .monospacedDigit()
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
    }
}
