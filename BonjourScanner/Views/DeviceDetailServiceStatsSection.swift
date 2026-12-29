import SwiftUI

struct DeviceDetailServiceStatsSection: View {
    let viewModel: DeviceDetailViewModel

    var body: some View {
        SettingsSectionCard(icon: "chart.bar", title: "Service Statistics") {
            HStack(spacing: 12) {
                statTile(label: "Total", value: "\(viewModel.serviceStats.totalCount)")
                statTile(label: "Unique Types", value: "\(viewModel.serviceStats.uniqueTypes)")
                if let portRange = viewModel.serviceStats.portRange {
                    statTile(label: "Port Range", value: "\(portRange.min)–\(portRange.max)")
                }
            }
        }
    }

    private func statTile(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(0.5)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(AppTheme.elevatedBackground.opacity(0.6))
        )
    }
}
