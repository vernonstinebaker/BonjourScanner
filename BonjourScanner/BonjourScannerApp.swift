//
//  BonjourScannerApp.swift
//  BonjourScanner
//
//  Created by Vernon Stinebaker on 9/9/25.
//

import SwiftUI

@main
struct BonjourScannerApp: App {
    @StateObject private var appModel = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appModel)
                .task { appModel.start() }
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .background || newPhase == .inactive {
                // Save device data when app goes to background or becomes inactive
                appModel.saveOfflineData()
            }
        }
        .commands {
            AppMenuCommands(appModel: appModel)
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
