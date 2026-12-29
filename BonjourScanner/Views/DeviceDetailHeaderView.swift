import BonjourCore
import SwiftUI

struct DeviceDetailHeaderView: View {
    @ObservedObject var viewModel: DeviceDetailViewModel

    private var device: Device { viewModel.device }

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.15))
                .frame(width: 72, height: 72)
                .overlay(Image(systemName: viewModel.iconName).foregroundColor(.green))
            VStack(alignment: .leading, spacing: 6) {
                Text(viewModel.cleanHostname).font(.title2).bold()
                if let type = device.deviceType {
                    Text(type).font(.subheadline).foregroundColor(.primary.opacity(0.85))
                }
                if let ip = viewModel.primaryIPAddress {
                    Text(ip).foregroundColor(.green).font(.callout)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if let vendor = device.vendor, !vendor.isEmpty {
                        Text(vendor)
                            .font(.caption)
                            .foregroundColor(.primary)
                    }
                    Text(device.mac ?? "Unknown MAC")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            Circle()
                .fill(viewModel.isOnline ? Color.green : Color.red)
                .frame(width: 12, height: 12)
        }
    }
}
