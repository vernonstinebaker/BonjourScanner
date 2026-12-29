import BonjourCore
import SwiftUI

struct DeviceDetailHeaderView: View {
    let viewModel: DeviceDetailViewModel
    @State private var didCopyMAC = false

    private var device: Device { viewModel.device }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(viewModel.isOnline ? AppTheme.accentSoft : Color.secondary.opacity(0.12))
                    .frame(width: 64, height: 64)
                Image(systemName: viewModel.iconName)
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(viewModel.isOnline ? AppTheme.accent : .secondary)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(viewModel.cleanHostname)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    SettingsTagBadge(
                        text: viewModel.isOnline ? "Online" : "Offline",
                        tint: viewModel.isOnline ? AppTheme.accent : .secondary
                    )
                }

                if let type = device.deviceType, !type.isEmpty {
                    Text(type)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 12) {
                    if let ip = viewModel.primaryIPAddress {
                        Text(ip)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(AppTheme.accent)
                            .textSelection(.enabled)
                    }
                    if let vendor = device.vendor, !vendor.isEmpty {
                        Text(vendor)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let mac = device.mac, !mac.isEmpty {
                    HStack(spacing: 6) {
                        Text("MAC")
                            .font(.system(size: 9, weight: .bold))
                            .tracking(0.5)
                            .foregroundStyle(.tertiary)
                        Text(mac)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Button {
                            copyMAC(mac)
                        } label: {
                            Image(systemName: didCopyMAC ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10))
                                .foregroundStyle(didCopyMAC ? AppTheme.accent : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Copy MAC address")
                        .accessibilityLabel(didCopyMAC ? "Copied MAC address" : "Copy MAC address")
                    }
                }
            }
            Spacer()
        }
        .padding(18)
        .instrumentCard(cornerRadius: 14)
    }

    private func copyMAC(_ value: String) {
        #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(value, forType: .string)
        #else
            UIPasteboard.general.string = value
        #endif
        didCopyMAC = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            didCopyMAC = false
        }
    }
}
