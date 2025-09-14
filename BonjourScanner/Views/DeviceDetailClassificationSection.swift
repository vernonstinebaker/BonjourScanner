import SwiftUI

struct DeviceDetailClassificationSection: View {
    @ObservedObject var viewModel: DeviceDetailViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Classification").font(.headline)
            HStack {
                Text("Type:").font(.subheadline)
                Text(viewModel.classificationInfo.deviceType ?? "Unknown")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Text(viewModel.classificationInfo.confidence.description)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.2))
                    .cornerRadius(8)
            }
            if let reasoning = viewModel.classificationInfo.reasoning {
                Text("Reason: \(reasoning)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}
