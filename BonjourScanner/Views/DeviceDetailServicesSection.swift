import BonjourCore
import SwiftUI

struct DeviceDetailServicesSection: View {
    let viewModel: DeviceDetailViewModel
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let compiledResult = ServiceLabelCompiler.shared.compile(
            for: viewModel.device.services,
            maxVisible: appModel.servicePillMaxVisible
        )
        SettingsSectionCard(icon: "dot.radiowaves.left.and.right", title: "Services") {
            if viewModel.device.services.isEmpty {
                Text("No advertised Bonjour services discovered.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    if !compiledResult.pillLabels.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(compiledResult.pillLabels, id: \.self) { label in
                                    let baseLabel = label.hasPrefix("+")
                                        ? label
                                        : (label.components(separatedBy: " ×").first ?? label)
                                    Text(label)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(label.hasPrefix("+") ? Color.secondary : .white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(
                                            label.hasPrefix("+")
                                                ? Color.primary.opacity(0.08)
                                                : serviceChipColor(for: baseLabel)
                                        )
                                        .clipShape(Capsule())
                                }
                            }
                        }
                        if compiledResult.overflow > 0 {
                            Text("+\(compiledResult.overflow) more shown in the categorized list below.")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    ForEach(ServiceCategory.allCases, id: \.self) { category in
                        if let services = viewModel.servicesByCategory[category], !services.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(category.rawValue.uppercased())
                                    .font(.system(size: 10, weight: .bold))
                                    .tracking(0.5)
                                    .foregroundStyle(.secondary)

                                ForEach(services, id: \.self) { service in
                                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                                        Text(service.displayName)
                                            .font(.subheadline)
                                        if !service.displayName.contains(":") {
                                            Text(verbatim: ":\(service.port)")
                                                .font(.system(.caption, design: .monospaced))
                                                .monospacedDigit()
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Text(service.type)
                                            .font(.system(.caption2, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
