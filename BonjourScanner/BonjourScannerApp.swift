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
            FileCommands(appModel: appModel)
        }
    }
}

struct FileCommands: Commands {
    let appModel: AppModel

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Divider()
            Button("Clear KV Store") {
                Task { await clearKVStore() }
            }
            .keyboardShortcut("k", modifiers: [.command, .shift])
            Button("Toggle Logging") {
                appModel.toggleLogging()
            }
            .keyboardShortcut("l", modifiers: [.command, .shift])
        }
    }

    private func clearKVStore() async {
        appModel.clearAllData()
    }
}
