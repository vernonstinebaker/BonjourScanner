import BonjourCore
import SwiftUI

struct DeviceDetailClassificationSection: View {
    let viewModel: DeviceDetailViewModel

    var body: some View {
        SettingsSectionCard(icon: "sparkles", title: "Classification") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.classificationInfo.deviceType ?? "Unclassified")
                        .font(.headline)
                    if let reasoning = viewModel.classificationInfo.reasoning, !reasoning.isEmpty {
                        Text(reasoning)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                SettingsTagBadge(
                    text: "\(viewModel.classificationInfo.confidence.description) Confidence",
                    tint: confidenceColor
                )
            }
        }
    }

    private var confidenceColor: Color {
        switch viewModel.classificationInfo.confidence {
        case .high: AppTheme.accent
        case .medium: .orange
        case .low: .secondary
        case .unknown: .secondary
        }
    }
}
