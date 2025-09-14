import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appModel: AppModel
    @Binding var isPresented: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Logging")) {
                    Picker("Log Level", selection: Binding(get: { appModel.logLevel }, set: { appModel.setLogLevel($0) })) {
                        ForEach(LoggingService.LogLevel.allCases, id: \.self) { level in
                            Text(levelName(level)).tag(level)
                        }
                    }
                    Button("Toggle Logging Capture") {
                        appModel.toggleLogging()
                    }
                    .keyboardShortcut("l", modifiers: [.command, .shift])
                }
                Section(header: Text("Data")) {
                    Button(role: .destructive) {
                        appModel.clearKVStore()
                    } label: {
                        Text("Clear KV Store")
                    }
                    Button(role: .destructive) {
                        appModel.clearAllData()
                    } label: {
                        Text("Clear KV Store & Devices")
                    }
                    Button("Save Offline Snapshot") { appModel.saveOfflineData() }
                }
                Section {
                    Button("Close") { isPresented = false }
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .automatic) { Button("Done") { isPresented = false } } }
        }
        .frame(minWidth: 420, minHeight: 380)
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
