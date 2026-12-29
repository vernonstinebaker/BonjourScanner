import BonjourCore
import SwiftUI

struct DeviceDetailDiscoverySection: View {
    let device: Device

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Discovery Information").font(.headline)
            if let firstSeen = device.firstSeen {
                HStack {
                    Text("First Seen:").font(.subheadline)
                    Text(formatDate(firstSeen)).font(.subheadline).foregroundColor(.secondary)
                }
            }
            if let lastSeen = device.lastSeen {
                HStack {
                    Text("Last Seen:").font(.subheadline)
                    Text(formatDate(lastSeen)).font(.subheadline).foregroundColor(.secondary)
                }
            }
            if let discoveryMethod = device.discoveryMethod {
                HStack {
                    Text("Discovered via:").font(.subheadline)
                    Text(discoveryMethod.rawValue).font(.subheadline).foregroundColor(.secondary)
                }
            }
        }
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
