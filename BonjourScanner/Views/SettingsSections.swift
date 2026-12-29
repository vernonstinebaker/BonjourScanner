import BonjourCore
import SwiftUI

struct SettingsGeneralSection: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        SettingsSectionCard(
            icon: "tag",
            title: "Service Pills",
            subtitle: "Limit how many service badges appear on each device card before collapsing overflow."
        ) {
            HStack {
                Text("Maximum visible pills")
                    .font(.subheadline)
                Spacer()
                Text("\(appModel.servicePillMaxVisible)")
                    .font(.system(.headline, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(AppTheme.accent)
                    .frame(minWidth: 28, alignment: .trailing)
                Stepper(
                    "Maximum visible pills",
                    value: Binding(
                        get: { appModel.servicePillMaxVisible },
                        set: { appModel.setServicePillMaxVisible($0) }
                    ),
                    in: 4 ... 30
                )
                .labelsHidden()
            }
        }
    }
}

struct SettingsDiagnosticsSection: View {
    @Environment(AppModel.self) private var appModel
    @Binding var loggingEnabled: Bool
    @State private var didCopyLogs = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionCard(
                icon: "line.3.horizontal.decrease.circle",
                title: "Log Filtering",
                subtitle: "Control verbosity captured in the in-memory ring buffer."
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    Picker(
                        "Log Level",
                        selection: Binding(
                            get: { appModel.logLevel },
                            set: { appModel.setLogLevel($0) }
                        )
                    ) {
                        ForEach(LoggingService.LogLevel.allCases, id: \.self) { level in
                            Text(levelName(level)).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack(spacing: 10) {
                        Button {
                            loggingEnabled.toggle()
                            appModel.toggleLogging()
                        } label: {
                            Label(
                                loggingEnabled ? "Pause Capture" : "Resume Capture",
                                systemImage: loggingEnabled ? "pause.circle" : "play.circle"
                            )
                        }
                        .buttonStyle(SettingsActionButtonStyle())

                        Button(action: copyLogs) {
                            Label(
                                didCopyLogs ? "Copied" : "Copy Logs",
                                systemImage: didCopyLogs ? "checkmark" : "doc.on.doc"
                            )
                        }
                        .buttonStyle(SettingsActionButtonStyle())
                        .disabled(appModel.debugLog.isEmpty)

                        Button {
                            appModel.clearDebugLog()
                        } label: {
                            Label("Clear", systemImage: "trash")
                        }
                        .buttonStyle(SettingsActionButtonStyle(isDestructive: true))
                        .disabled(appModel.debugLog.isEmpty)
                    }
                }
            }

            SettingsSectionCard(icon: "terminal", title: "Recent Logs (\(appModel.debugLog.count))") {
                if appModel.debugLog.isEmpty {
                    Text("No diagnostic entries recorded yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 8)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(appModel.debugLog.suffix(80).enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(minHeight: 160, maxHeight: 240)
                }
            }
        }
    }

    private func levelName(_ level: LoggingService.LogLevel) -> String {
        switch level {
        case .trace: "Trace"
        case .debug: "Debug"
        case .info: "Info"
        case .warn: "Warn"
        case .error: "Error"
        }
    }

    private func copyLogs() {
        let joined = appModel.debugLog.joined(separator: "\n")
        #if os(macOS)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(joined, forType: .string)
        #else
            UIPasteboard.general.string = joined
        #endif
        didCopyLogs = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            didCopyLogs = false
        }
    }
}

struct SettingsStorageSection: View {
    @Environment(AppModel.self) private var appModel
    @Binding var showClearKVConfirmation: Bool
    @Binding var showClearAllConfirmation: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionCard(
                icon: "icloud",
                title: "Persistence Status",
                subtitle: "Snapshots are always saved locally; iCloud KV sync activates automatically when signed in."
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("iCloud Key-Value Store")
                            .font(.subheadline)
                        Spacer()
                        SettingsTagBadge(
                            text: appModel.isICloudAvailable ? "Available" : "Local Only",
                            tint: appModel.isICloudAvailable ? AppTheme.accent : .secondary
                        )
                    }
                    HStack {
                        Text("Last Snapshot / Sync")
                            .font(.subheadline)
                        Spacer()
                        Text(
                            appModel.lastSyncDate.map {
                                $0.formatted(date: .abbreviated, time: .shortened)
                            } ?? "Not yet saved"
                        )
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Devices in Memory")
                            .font(.subheadline)
                        Spacer()
                        Text("\(appModel.devices.count)")
                            .font(.system(.subheadline, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }

            SettingsSectionCard(icon: "externaldrive.badge.timemachine", title: "Actions") {
                HStack(spacing: 10) {
                    Button {
                        appModel.saveOfflineData()
                    } label: {
                        Label("Save Snapshot", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(SettingsActionButtonStyle(isPrimary: true))

                    Button {
                        showClearKVConfirmation = true
                    } label: {
                        Label("Clear KV Store", systemImage: "icloud.slash")
                    }
                    .buttonStyle(SettingsActionButtonStyle(isDestructive: true))

                    Button {
                        showClearAllConfirmation = true
                    } label: {
                        Label("Clear All", systemImage: "trash")
                    }
                    .buttonStyle(SettingsActionButtonStyle(isDestructive: true))
                }
            }
        }
    }
}

struct SettingsAboutSection: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        SettingsSectionCard(icon: "dot.radiowaves.left.and.right", title: "BonjourScanner") {
            VStack(alignment: .leading, spacing: 10) {
                Text(
                    "A fast, lightweight Bonjour/mDNS network discovery and device identification app " +
                        "for macOS and iOS."
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                Divider()
                aboutRow(label: "Version", value: AppVersion.current.shortVersion)
                aboutRow(label: "Build", value: AppVersion.current.buildNumber)
                aboutRow(label: "Commit", value: AppVersion.current.gitCommit)
                aboutRow(label: "Full Stamp", value: AppVersion.current.displayString)
                aboutRow(label: "License", value: "MIT License")
                if appModel.isDemoMode {
                    Divider()
                    HStack {
                        Text("Session Mode")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                        SettingsTagBadge(text: "Synthetic Fixtures", tint: .orange)
                    }
                }
            }
        }
    }

    private func aboutRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(.subheadline, design: .monospaced))
                .monospacedDigit()
                .textSelection(.enabled)
        }
    }
}
