import BonjourCore
import SwiftUI

struct DeviceDetailView: View {
    let deviceStore: DeviceStore
    let deviceKey: String
    let dismissAction: () -> Void
    @StateObject private var viewModel: DeviceDetailViewModel

    init(deviceStore: DeviceStore, deviceKey: String, device: Device, dismissAction: @escaping () -> Void) {
        self.deviceStore = deviceStore
        self.deviceKey = deviceKey
        self.dismissAction = dismissAction
        self._viewModel = StateObject(wrappedValue: DeviceDetailViewModel(deviceStore: deviceStore, deviceKey: deviceKey, initialDevice: device))
    }

    private var device: Device { viewModel.device }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    DeviceDetailHeaderView(viewModel: viewModel)
                    DeviceDetailClassificationSection(viewModel: viewModel)
                    DeviceDetailDiscoverySection(device: device)
                    DeviceDetailServicesSection(viewModel: viewModel)
                    DeviceDetailIPsSection(viewModel: viewModel)
                    DeviceDetailServiceStatsSection(viewModel: viewModel)
                }
                .padding()
            }
            .navigationTitle("Device Details")
            .toolbar { ToolbarItem(placement: .automatic) { Button("Close", action: dismissAction) } }
        }
    }
}
