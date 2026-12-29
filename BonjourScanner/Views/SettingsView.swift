import BonjourCore
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general = "General"
    case diagnostics = "Diagnostics"
    case storage = "Storage"
    case about = "About"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .general: "slider.horizontal.3"
        case .diagnostics: "waveform.path.ecg"
        case .storage: "internaldrive"
        case .about: "info.circle"
        }
    }

    var description: String {
        switch self {
        case .general: "Display density and service badge preferences."
        case .diagnostics: "Log level filtering, capture toggle, and live diagnostics."
        case .storage: "Snapshot persistence and iCloud key-value storage status."
        case .about: "Build provenance, version stamp, and project information."
        }
    }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var appModel
    var dismissAction: (() -> Void)?
    var initialSection: SettingsSection = .general

    @State private var selectedSection: SettingsSection = .general
    @State private var showClearAllConfirmation = false
    @State private var showClearKVConfirmation = false
    @State private var loggingEnabled = true
    @Namespace private var sidebarHighlight

    var body: some View {
        #if os(macOS)
            macOSSettingsShell
                .frame(minWidth: 740, minHeight: 520)
                .background(AppTheme.windowBackground)
                .onAppear { selectedSection = initialSection }
        #else
            iOSSettingsSheet
        #endif
    }

    private var macOSSettingsShell: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Settings")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let dismissAction {
                        Button(action: dismissAction) {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close Settings")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 16)
                .padding(.bottom, 8)

                ForEach(SettingsSection.allCases) { section in
                    sidebarItem(for: section)
                }

                Spacer()

                VStack(alignment: .leading, spacing: 2) {
                    Text("VERSION")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(.tertiary)
                    Text("\(AppVersion.current.shortVersion) · \(AppVersion.current.gitCommit)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(AppVersion.current.displayString)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
            }
            .frame(width: 205)
            .background(AppTheme.windowBackground)

            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)

            VStack(spacing: 0) {
                SettingsHeader(title: selectedSection.rawValue, description: selectedSection.description)
                ScrollView {
                    sectionContent(for: selectedSection)
                        .padding(.horizontal, 24)
                        .padding(.top, 20)
                        .padding(.bottom, 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .modifier(ClearDataDialogs(
            showClearAll: $showClearAllConfirmation,
            showClearKV: $showClearKVConfirmation,
            appModel: appModel
        ))
    }

    private func sidebarItem(for section: SettingsSection) -> some View {
        let isSelected = selectedSection == section
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                selectedSection = section
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: section.icon)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? AppTheme.accent : .secondary)
                    .frame(width: 22)
                Text(section.rawValue)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular, design: .rounded))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(AppTheme.accentSoft)
                        .matchedGeometryEffect(id: "settings-sidebar-pill", in: sidebarHighlight)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 8)
        .accessibilityLabel(section.rawValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    #if !os(macOS)
        private var iOSSettingsSheet: some View {
            NavigationStack {
                ScrollView {
                    VStack(spacing: 16) {
                        SettingsGeneralSection()
                        SettingsDiagnosticsSection(loggingEnabled: $loggingEnabled)
                        SettingsStorageSection(
                            showClearKVConfirmation: $showClearKVConfirmation,
                            showClearAllConfirmation: $showClearAllConfirmation
                        )
                        SettingsAboutSection()
                    }
                    .padding(16)
                }
                .background(AppTheme.windowBackground)
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if let dismissAction {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done", action: dismissAction)
                        }
                    }
                }
                .modifier(ClearDataDialogs(
                    showClearAll: $showClearAllConfirmation,
                    showClearKV: $showClearKVConfirmation,
                    appModel: appModel
                ))
            }
        }
    #endif

    @ViewBuilder
    private func sectionContent(for section: SettingsSection) -> some View {
        switch section {
        case .general:
            SettingsGeneralSection()
        case .diagnostics:
            SettingsDiagnosticsSection(loggingEnabled: $loggingEnabled)
        case .storage:
            SettingsStorageSection(
                showClearKVConfirmation: $showClearKVConfirmation,
                showClearAllConfirmation: $showClearAllConfirmation
            )
        case .about:
            SettingsAboutSection()
        }
    }
}

private struct ClearDataDialogs: ViewModifier {
    @Binding var showClearAll: Bool
    @Binding var showClearKV: Bool
    let appModel: AppModel

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Clear all stored and discovered devices?",
                isPresented: $showClearAll,
                titleVisibility: .visible
            ) {
                Button("Clear All Data", role: .destructive) { appModel.clearAllData() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes devices from the current session and clears iCloud KV storage.")
            }
            .confirmationDialog(
                "Clear iCloud KV store?",
                isPresented: $showClearKV,
                titleVisibility: .visible
            ) {
                Button("Clear KV Store", role: .destructive) { appModel.clearKVStore() }
                Button("Cancel", role: .cancel) {}
            }
    }
}
