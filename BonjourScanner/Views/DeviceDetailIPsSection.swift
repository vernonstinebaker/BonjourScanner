import SwiftUI

struct DeviceDetailIPsSection: View {
    let viewModel: DeviceDetailViewModel
    @State private var copiedIP: String?

    var body: some View {
        SettingsSectionCard(icon: "network", title: "IP Addresses") {
            if viewModel.allIPAddresses.isEmpty {
                Text("No IP addresses recorded")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(viewModel.allIPAddresses, id: \.self) { ip in
                        HStack {
                            Text(ip)
                                .font(.system(.callout, design: .monospaced))
                                .monospacedDigit()
                                .textSelection(.enabled)
                            Spacer()
                            if ip == viewModel.primaryIPAddress {
                                SettingsTagBadge(text: "Primary", tint: AppTheme.accent)
                            }
                            Button {
                                copyToPasteboard(ip)
                            } label: {
                                Image(systemName: copiedIP == ip ? "checkmark" : "doc.on.doc")
                                    .font(.caption)
                                    .foregroundStyle(copiedIP == ip ? AppTheme.accent : .secondary)
                            }
                            .buttonStyle(.plain)
                            .help("Copy \(ip)")
                            .accessibilityLabel(copiedIP == ip ? "Copied \(ip)" : "Copy \(ip)")
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
        }
    }

    private func copyToPasteboard(_ value: String) {
        #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
        #else
            UIPasteboard.general.string = value
        #endif
        copiedIP = value
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            if copiedIP == value { copiedIP = nil }
        }
    }
}
