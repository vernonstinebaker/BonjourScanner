import SwiftUI

struct ContentView: View {
    @StateObject private var scanner = BonjourScanner()
    @State private var isScanning = false

    var body: some View {
        NavigationView {
            VStack {
                HStack {
                    Button(action: {
                        if !isScanning {
                            scanner.startBrowsing()
                            isScanning = true
                        }
                    }) {
                        Text(isScanning ? "Scanning..." : "Start Scanning")
                    }
                    .disabled(isScanning)
                    Spacer()
                    Text("Devices: \(scanner.devices.count)")
                }
                .padding()

                List {
                    ForEach(scanner.devices.sorted(by: { $0.key < $1.key }), id: \.key) { (key, device) in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Device: \(device.hostname)")
                                .font(.headline)
                            Text("IPs: \(device.ips.sorted().joined(separator: ", "))")
                                .font(.subheadline)
                            Text("MAC: \(device.mac ?? "Unknown")")
                                .font(.subheadline)
                            Text("Vendor: \(device.vendor ?? "Unknown")")
                                .font(.subheadline)
                            Text("Device Type: \(device.deviceType ?? "Unknown")")
                                .font(.subheadline)
                            Text("Services: \(device.services.sorted().joined(separator: ", "))")
                                .font(.subheadline)
                        }
                        .padding(.vertical, 8)
                    }
                }
                .listStyle(PlainListStyle())
            }
            .navigationTitle("Bonjour Devices")
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}