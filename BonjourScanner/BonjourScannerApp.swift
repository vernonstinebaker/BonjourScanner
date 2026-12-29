import BonjourCore
import SwiftUI

@main
struct BonjourScannerApp: App {
    private var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private var wantsDemoFixtures: Bool {
        let args = ProcessInfo.processInfo.arguments
        let env = ProcessInfo.processInfo.environment
        return args.contains("--demo-fixtures") || env["BONJOURSCANNER_DEMO_FIXTURES"] == "1"
    }

    private var wantsDemoEmpty: Bool {
        let args = ProcessInfo.processInfo.arguments
        let env = ProcessInfo.processInfo.environment
        return args.contains("--demo-empty") || env["BONJOURSCANNER_DEMO_EMPTY"] == "1"
    }

    @State private var appModel: AppModel

    @Environment(\.scenePhase) private var scenePhase

    init() {
        let loadICloud = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
            && !ProcessInfo.processInfo.arguments.contains("--demo-fixtures")
            && !ProcessInfo.processInfo.arguments.contains("--demo-empty")
            && ProcessInfo.processInfo.environment["BONJOURSCANNER_DEMO_FIXTURES"] != "1"
            && ProcessInfo.processInfo.environment["BONJOURSCANNER_DEMO_EMPTY"] != "1"
        _appModel = State(initialValue: AppModel(loadFromICloud: loadICloud))
    }

    var body: some Scene {
        WindowGroup {
            if isRunningTests {
                EmptyView()
            } else {
                ContentView()
                    .environment(appModel)
                    .task {
                        if wantsDemoEmpty {
                            appModel.enableEmptyDemoMode()
                        } else if wantsDemoFixtures {
                            appModel.loadSyntheticFixtures(
                                DemoFixtures.sampleDevices(),
                                sampleLogs: DemoFixtures.sampleLogs()
                            )
                        } else {
                            appModel.start()
                        }
                    }
            }
        }
        #if os(macOS)
        .defaultSize(width: 1120, height: 740)
        #endif
        .onChange(of: scenePhase) { _, newPhase in
            guard !isRunningTests, !appModel.isDemoMode else { return }
            if newPhase == .background || newPhase == .inactive {
                appModel.saveOfflineData()
            }
        }
        .commands {
            if !isRunningTests {
                AppMenuCommands(appModel: appModel)
            }
        }

        #if os(macOS)
            Settings {
                SettingsView()
                    .environment(appModel)
            }
        #endif
    }
}

struct AppMenuCommands: Commands {
    let appModel: AppModel

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Refresh Devices") {
                appModel.refresh()
            }
            .keyboardShortcut("r", modifiers: [.command])

            Button(appModel.isPaused ? "Resume Discovery" : "Pause Discovery") {
                appModel.togglePauseResume()
            }
            .keyboardShortcut("p", modifiers: [.command])

            Button("Save Snapshot") {
                appModel.saveOfflineData()
            }
            .keyboardShortcut("s", modifiers: [.command])
        }
        #if !os(macOS)
            CommandGroup(replacing: .appSettings) {
                Button("Settings...") {
                    NotificationCenter.default.post(name: .showSettingsRequested, object: nil)
                }
                .keyboardShortcut(",", modifiers: [.command])
            }
        #endif
    }
}

extension Notification.Name {
    static let showSettingsRequested = Notification.Name("showSettingsRequested")
}
