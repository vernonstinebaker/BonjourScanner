import SwiftUI

struct DeviceDetailIPsSection: View {
    @ObservedObject var viewModel: DeviceDetailViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("IP Addresses").font(.headline)
            ForEach(viewModel.allIPAddresses, id: \.self) { ip in
                Text(ip).font(.caption).foregroundColor(.secondary)
            }
        }
    }
}
