import SwiftUI

struct DeviceDetailServicesSection: View {
    @ObservedObject var viewModel: DeviceDetailViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Services").font(.headline)
            if viewModel.device.services.isEmpty {
                Text("None discovered").font(.caption).foregroundColor(.secondary)
            } else {
                ForEach(ServiceCategory.allCases, id: \.self) { category in
                    if let services = viewModel.servicesByCategory[category], !services.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(category.rawValue)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            ForEach(services, id: \.self) { service in
                                HStack {
                                    Text("•")
                                    Text(service.displayName)
                                        .font(.caption)
                                    Text(":\(service.port)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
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
