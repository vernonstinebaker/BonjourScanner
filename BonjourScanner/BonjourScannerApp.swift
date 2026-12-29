import BonjourCore
import SwiftUI

#if os(macOS)
    import AppKit
#endif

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

    private var demoColorScheme: ColorScheme? {
        let args = ProcessInfo.processInfo.arguments
        guard let index = args.firstIndex(of: "--demo-appearance"), index + 1 < args.count else {
            return nil
        }
        switch args[index + 1].lowercased() {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    @State private var appModel: AppModel

    @Environment(\.scenePhase) private var scenePhase

    init() {
        let args = ProcessInfo.processInfo.arguments
        let env = ProcessInfo.processInfo.environment
        let loadICloud = env["XCTestConfigurationFilePath"] == nil
            && !args.contains("--demo-fixtures")
            && !args.contains("--demo-empty")
            && env["BONJOURSCANNER_DEMO_FIXTURES"] != "1"
            && env["BONJOURSCANNER_DEMO_EMPTY"] != "1"
        _appModel = State(initialValue: AppModel(loadFromICloud: loadICloud))

        #if os(macOS)
            if let index = args.firstIndex(of: "--demo-appearance"), index + 1 < args.count {
                let mode = args[index + 1].lowercased()
                if mode == "light" {
                    NSApp?.appearance = NSAppearance(named: .aqua)
                } else if mode == "dark" {
                    NSApp?.appearance = NSAppearance(named: .darkAqua)
                }
            }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            if isRunningTests {
                EmptyView()
            } else {
                ContentView()
                    .environment(appModel)
                    .preferredColorScheme(demoColorScheme)
                    .task {
                        applyDemoAppearanceOnMac()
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
                    .preferredColorScheme(demoColorScheme)
            }
        #endif
    }

    private func applyDemoAppearanceOnMac() {
        #if os(macOS)
            guard let scheme = demoColorScheme else { return }
            NSApp?.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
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
