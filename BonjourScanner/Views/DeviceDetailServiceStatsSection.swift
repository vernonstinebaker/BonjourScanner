import SwiftUI

struct DeviceDetailServiceStatsSection: View {
    @ObservedObject var viewModel: DeviceDetailViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Service Statistics").font(.headline)
            HStack {
                VStack(alignment: .leading) {
                    Text("Total Services").font(.caption)
                    Text("\(viewModel.serviceStats.totalCount)").font(.title3).bold()
                }
                Spacer()
                VStack(alignment: .leading) {
                    Text("Unique Types").font(.caption)
                    Text("\(viewModel.serviceStats.uniqueTypes)").font(.title3).bold()
                }
                Spacer()
                if let portRange = viewModel.serviceStats.portRange {
                    VStack(alignment: .leading) {
                        Text("Port Range").font(.caption)
                        Text("\(portRange.min)-\(portRange.max)").font(.title3).bold()
                    }
                }
            }
        }
    }
}
