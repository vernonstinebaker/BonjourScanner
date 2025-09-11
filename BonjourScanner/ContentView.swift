import SwiftUI

struct ContentView: View {
    @StateObject private var scanner = BonjourScanner()
    @StateObject private var devicesViewModel: DevicesViewModel
    @StateObject private var networkInfo = NetworkInfoService() // added network info provider
    @State private var selectedDeviceKey: String? = nil
    @State private var isSearchPresented = false
    @State private var showErrorAlert = false

    private let accentGreen = Color(red: 0/255, green: 235/255, blue: 150/255)
    private let cardBackground = Color(red: 28/255, green: 33/255, blue: 51/255).opacity(0.62)
    private let backgroundGradient = LinearGradient(
        colors: [Color(red: 8/255, green: 10/255, blue: 26/255), Color(red: 18/255, green: 20/255, blue: 36/255)],
        startPoint: .top, endPoint: .bottom
    )

    init() {
        let scanner = BonjourScanner()
        self._scanner = StateObject(wrappedValue: scanner)
        self._devicesViewModel = StateObject(wrappedValue: DevicesViewModel(scanner: scanner))
    }

    var body: some View {
        ZStack {
            if scanner.currentError != nil {
                errorBanner
            } else {
                Text("Hello World")
            }
        }
        .alert(isPresented: $showErrorAlert) {
            Alert(
                title: Text("Network Error"),
                message: Text(scanner.currentError?.errorDescription ?? "An unknown error occurred"),
                primaryButton: .default(Text("Retry")) {
                    retryLastOperation()
                },
                secondaryButton: .cancel {
                    scanner.currentError = nil
                }
            )
        }
    }

    private var errorBanner: some View {
        VStack {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                    .font(.system(size: 16))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Network Issue")
                        .font(.subheadline)
                        .foregroundColor(.white)
                        .fontWeight(.semibold)

                    if let error = scanner.currentError {
                        Text(error.errorDescription ?? "Unknown error")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(2)
                    }
                }

                Spacer()

                Button(action: {
                    showErrorAlert = true
                }) {
                    Text("Details")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.2))
                        .cornerRadius(6)
                }
            }
            .padding(12)
            .background(Color.orange.opacity(0.1))
            .cornerRadius(8)
            .padding(.horizontal)

            Spacer()
        }
    }

    private func retryLastOperation() {
        // For now, just refresh the scanner
        scanner.refresh()
        scanner.currentError = nil
    }
}

// #Preview {
//     ContentView()
// }
