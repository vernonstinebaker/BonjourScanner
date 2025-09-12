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

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appCoordinator)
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
        await appCoordinator.clearAllData()
    }
}
