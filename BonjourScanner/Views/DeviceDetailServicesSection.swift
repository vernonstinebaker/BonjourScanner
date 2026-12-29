import BonjourCore
import SwiftUI

struct DeviceDetailServicesSection: View {
    @ObservedObject var viewModel: DeviceDetailViewModel
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        let compiledResult = ServiceLabelCompiler.shared.compile(for: viewModel.device.services, maxVisible: appModel.servicePillMaxVisible)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Services").font(.headline)
            if viewModel.device.services.isEmpty {
                Text("None discovered").font(.caption).foregroundColor(.secondary)
            } else {
                // Pill strip summary
                if !compiledResult.pillLabels.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(compiledResult.pillLabels, id: \.self) { label in
                                let baseLabel = label.hasPrefix("+") ? label : (label.components(separatedBy: " ×").first ?? label)
                                Text(label)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(label.hasPrefix("+") ? Color.white.opacity(0.08) : serviceChipColor(for: baseLabel))
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    if compiledResult.overflow > 0 {
                        Text("+\(compiledResult.overflow) more (see detailed list below)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                // Detailed categorized list
                ForEach(ServiceCategory.allCases, id: \.self) { category in
                    if let services = viewModel.servicesByCategory[category], !services.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(category.rawValue)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            ForEach(services, id: \.self) { service in
                                HStack(alignment: .firstTextBaseline, spacing: 4) {
                                    Text("•")
                                    Text(service.displayName)
                                        .font(.caption)
                                    if !service.displayName.contains(":") { // avoid duplicate port if displayName already has it
                                        Text(":\(service.port)")
                                            .font(.caption)
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Text(service.type)
                                        .font(.caption2)
                                        .foregroundColor(.secondary.opacity(0.7))
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }
}
