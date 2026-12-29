import BonjourCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appModel: AppModel
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [Color(red: 8/255, green: 10/255, blue: 26/255), Color(red: 18/255, green: 20/255, blue: 36/255)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        // Logging Section
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Logging").font(.headline).foregroundColor(.white)
                            Picker("Log Level", selection: Binding(get: { appModel.logLevel }, set: { appModel.setLogLevel($0) })) {
                                ForEach(LoggingService.LogLevel.allCases, id: \.self) { level in
                                    Text(levelName(level)).tag(level)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            Button(action: { appModel.toggleLogging() }) {
                                Label("Toggle Logging Capture", systemImage: "waveform")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(Color.white.opacity(0.08))
                                    .foregroundColor(Color(red: 0/255, green: 235/255, blue: 150/255))
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                        }
                        .padding(18)
                        .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.05), lineWidth: 1))

                        // Display Section
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Display").font(.headline).foregroundColor(.white)
                            HStack {
                                Text("Service Pills Max: \(appModel.servicePillMaxVisible)")
                                    .font(.caption).foregroundColor(.secondary)
                                Spacer()
                                Stepper(value: Binding(get: { appModel.servicePillMaxVisible }, set: { appModel.setServicePillMaxVisible($0) }), in: 4...30) { EmptyView() }
                                    .labelsHidden()
                            }
                        }
                        .padding(18)
                        .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.04)))
                        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.05), lineWidth: 1))

                        // Data Section
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Data").font(.headline).foregroundColor(.white)
                            Button(action: { appModel.clearKVStore() }) {
                                Text("Clear KV Store")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(Color.red.opacity(0.15))
                                    .foregroundColor(.red)
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                            Button(action: { appModel.clearAllData() }) {
                                Text("Clear KV Store & Devices")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(Color.red.opacity(0.18))
                                    .foregroundColor(.red)
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                            Button(action: { appModel.saveOfflineData() }) {
                                Text("Save Offline Snapshot")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 14).padding(.vertical, 8)
                                    .background(Color.white.opacity(0.08))
                                    .foregroundColor(Color(red: 0/255, green: 235/255, blue: 150/255))
                                    .clipShape(Capsule())
                            }.buttonStyle(.plain)
                        }

                        Spacer(minLength: 4)
                    }
                    .padding(24)
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .automatic) { Button("Done") { isPresented = false } } }
        }
        .frame(minWidth: 520, minHeight: 480)
    }

    private func levelName(_ level: LoggingService.LogLevel) -> String {
        switch level {
        case .trace: return "Trace"
        case .debug: return "Debug"
        case .info: return "Info"
        case .warn: return "Warn"
        case .error: return "Error"
        }
    }
}
