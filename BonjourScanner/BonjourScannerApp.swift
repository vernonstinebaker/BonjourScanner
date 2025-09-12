//
//  BonjourScannerApp.swift
//  BonjourScanner
//
//  Created by Vernon Stinebaker on 9/9/25.
//

import SwiftUI

@main
struct BonjourScannerApp: App {
    @StateObject private var appCoordinator = AppCoordinator()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appCoordinator)
                .environmentObject(appCoordinator.deviceStore) // Inject DeviceStore as recommended
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .background || newPhase == .inactive {
                // Save device data when app goes to background or becomes inactive
                appCoordinator.saveOfflineData()
            }
        }
        .commands {
            FileCommands(appCoordinator: appCoordinator)
        }
    }
}

struct FileCommands: Commands {
    let appCoordinator: AppCoordinator

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Divider()
            Button("Clear KV Store") {
                Task {
                    await clearKVStore()
                }
            }
            .keyboardShortcut("k", modifiers: [.command, .shift])
        }
    }

    private func clearKVStore() async {
        appCoordinator.clearAllData()
    }
}
