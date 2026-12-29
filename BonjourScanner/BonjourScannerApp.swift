//
//  BonjourScannerApp.swift
//  BonjourScanner
//
//  Created by Vernon Stinebaker on 9/9/25.
//

import BonjourCore
import SwiftUI

@main
struct BonjourScannerApp: App {
    // Skip full app initialization during XCTest runs to avoid interfering with test lifecycle.
    private var isRunningTests: Bool { ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil }

    @StateObject private var appModel = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            if isRunningTests {
                // Minimal empty view when under test to prevent unintended background tasks / UI.
                EmptyView()
            } else {
                ContentView()
                    .environmentObject(appModel)
                    .task { appModel.start() }
            }
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            guard !isRunningTests else { return }
            if newPhase == .background || newPhase == .inactive {
                // Save device data when app goes to background or becomes inactive
                appModel.saveOfflineData()
            }
        }
        .commands {
            if !isRunningTests { // suppress menu commands in test mode
                AppMenuCommands(appModel: appModel)
            }
        }
    }
}

extension Notification.Name {
    static let showSettingsRequested = Notification.Name("showSettingsRequested")
}

struct AppMenuCommands: Commands {
    let appModel: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings...") {
                NotificationCenter.default.post(name: .showSettingsRequested, object: nil)
            }
            .keyboardShortcut(",", modifiers: [.command])
        }
        

    }
}
