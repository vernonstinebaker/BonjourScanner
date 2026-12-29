import BonjourCore
import SwiftUI

struct DeviceDetailView: View {
    let deviceStore: DeviceStore
    let deviceKey: String
    let dismissAction: (() -> Void)?
    @State private var viewModel: DeviceDetailViewModel

    init(
        deviceStore: DeviceStore,
        deviceKey: String,
        device: Device,
        dismissAction: (() -> Void)? = nil
    ) {
        self.deviceStore = deviceStore
        self.deviceKey = deviceKey
        self.dismissAction = dismissAction
        _viewModel = State(
            initialValue: DeviceDetailViewModel(
                deviceStore: deviceStore,
                deviceKey: deviceKey,
                initialDevice: device
            )
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                DeviceDetailHeaderView(viewModel: viewModel)
                DeviceDetailServiceStatsSection(viewModel: viewModel)
                DeviceDetailClassificationSection(viewModel: viewModel)
                DeviceDetailServicesSection(viewModel: viewModel)
                DeviceDetailIPsSection(viewModel: viewModel)
                DeviceDetailDiscoverySection(device: viewModel.device)
            }
            .padding(20)
            .frame(maxWidth: 780, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(AppTheme.windowBackground)
        .navigationTitle(viewModel.cleanHostname)
        .toolbar {
            if let dismissAction {
                ToolbarItem(placement: .automatic) {
                    Button("Close", action: dismissAction)
                }
            }
        }
    }
}
