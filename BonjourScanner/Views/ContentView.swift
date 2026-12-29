import BonjourCore
import SwiftUI

enum PresenceFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case online = "Online"
    case offline = "Offline"

    var id: String { rawValue }
}

struct ContentView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedDeviceKey: String?
    @State private var isSettingsPresented = false
    @State private var settingsInitialSection: SettingsSection = .general
    @State private var searchText = ""
    @State private var presenceFilter: PresenceFilter = .all
    @State private var selectedDeviceType: String?
    @State private var selectedVendor: String?

    private var listModel: DeviceListModel {
        DeviceListModel(
            devices: appModel.devices,
            searchText: searchText,
            selectedDeviceType: selectedDeviceType,
            selectedVendor: selectedVendor
        )
    }

    private var filteredDevices: [String: Device] {
        switch presenceFilter {
        case .all: listModel.filteredDevices
        case .online: listModel.filteredDevices.filter(\.value.isOnline)
        case .offline: listModel.filteredDevices.filter { !$0.value.isOnline }
        }
    }

    private var filteredKeys: [String] {
        let current = filteredDevices
        return listModel.filteredKeys.filter { current[$0] != nil }
    }

    private var hasActiveFilters: Bool {
        !searchText.isEmpty || presenceFilter != .all || selectedDeviceType != nil || selectedVendor != nil
    }

    var body: some View {
        Group {
            #if os(macOS)
                splitLayout
            #else
                if horizontalSizeClass == .regular {
                    splitLayout
                } else {
                    compactLayout
                }
            #endif
        }
        .tint(AppTheme.accent)
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView(dismissAction: { isSettingsPresented = false }, initialSection: settingsInitialSection)
                .environment(appModel)
        }
        .onReceive(NotificationCenter.default.publisher(for: .showSettingsRequested)) { _ in
            isSettingsPresented = true
        }
        .onChange(of: filteredKeys) { _, keys in
            ensureSelection(in: keys)
        }
        .onAppear {
            handleDemoSettingsArg()
            ensureSelection(in: filteredKeys)
        }
    }

    private var splitLayout: some View {
        NavigationSplitView {
            deviceListColumn(isCompact: false)
                .navigationSplitViewColumnWidth(min: 330, ideal: 390, max: 480)
                .toolbar { toolbarContent }
        } detail: {
            if let key = selectedDeviceKey, let device = appModel.devices[key] {
                DeviceDetailView(deviceStore: appModel.deviceStore, deviceKey: key, device: device)
                    .id(key)
            } else if appModel.devices.isEmpty {
                emptyStateView
                    .navigationTitle("BonjourScanner")
            } else {
                ContentUnavailableView(
                    "Select a Device",
                    systemImage: "dot.radiowaves.left.and.right",
                    description: Text(
                        "Choose a discovered device from the list to inspect its services, " +
                            "IP addresses, and classification."
                    )
                )
                .background(AppTheme.windowBackground)
                .navigationTitle("BonjourScanner")
            }
        }
        .searchable(text: $searchText, prompt: "Search hostname, IP, vendor, service…")
    }

    private var compactLayout: some View {
        NavigationStack {
            deviceListColumn(isCompact: true)
                .navigationTitle("BonjourScanner")
                .toolbar { toolbarContent }
                .navigationDestination(for: String.self) { key in
                    if let device = appModel.devices[key] {
                        DeviceDetailView(deviceStore: appModel.deviceStore, deviceKey: key, device: device)
                    } else {
                        ContentUnavailableView("Device Unavailable", systemImage: "wifi.slash")
                    }
                }
        }
        .searchable(text: $searchText, prompt: "Search devices, IPs, services…")
    }

    private func deviceListColumn(isCompact: Bool) -> some View {
        VStack(spacing: 0) {
            DiscoveryStatusHeader(
                statusDotColor: statusDotColor,
                statusSummaryText: statusSummaryText,
                storageBadgeText: storageBadgeText,
                isICloudAvailable: appModel.isICloudAvailable,
                isAnimating: !reduceMotion && !appModel.isPaused && !appModel.isDemoMode,
                deviceCount: listModel.deviceCount,
                onlineCount: listModel.onlineCount,
                serviceCount: listModel.serviceCount
            )
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 8)

            DeviceFilterBar(
                presenceFilter: $presenceFilter,
                selectedDeviceType: $selectedDeviceType,
                selectedVendor: $selectedVendor,
                availableDeviceTypes: listModel.availableDeviceTypes,
                availableVendors: listModel.availableVendors,
                hasActiveFilters: hasActiveFilters,
                clearAction: clearFilters
            )
            .padding(.bottom, 8)

            Divider()

            if filteredKeys.isEmpty {
                if isCompact {
                    emptyStateView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text(hasActiveFilters ? "No matching devices" : "No devices discovered yet")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredKeys, id: \.self) { key in
                            if let device = filteredDevices[key] {
                                deviceRow(key: key, device: device, isCompact: isCompact)
                            }
                        }
                    }
                    .padding(14)
                    #if !os(macOS)
                        .padding(.bottom, isCompact ? 80 : 12)
                    #endif
                }
            }
        }
        .background(AppTheme.windowBackground)
    }

    @ViewBuilder
    private func deviceRow(key: String, device: Device, isCompact: Bool) -> some View {
        if isCompact {
            NavigationLink(value: key) {
                DeviceCardView(device: device, maxVisible: appModel.servicePillMaxVisible, isSelected: false)
            }
            .buttonStyle(.plain)
        } else {
            Button {
                selectedDeviceKey = key
            } label: {
                DeviceCardView(
                    device: device,
                    maxVisible: appModel.servicePillMaxVisible,
                    isSelected: selectedDeviceKey == key
                )
            }
            .buttonStyle(.plain)
        }
    }

    private var emptyStateView: some View {
        DiscoveryEmptyStateView(
            hasActiveFilters: hasActiveFilters,
            isPaused: appModel.isPaused,
            isDemoMode: appModel.isDemoMode,
            clearFiltersAction: clearFilters,
            resumeAction: { appModel.resume() },
            refreshAction: { appModel.refresh() }
        )
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .automatic) {
            DiscoveryToolbarButtons(
                isPaused: appModel.isPaused,
                togglePauseAction: { appModel.togglePauseResume() },
                refreshAction: { appModel.refresh() },
                saveAction: { appModel.saveOfflineData() },
                settingsAction: { isSettingsPresented = true }
            )
        }
    }
}

private extension ContentView {
    func ensureSelection(in keys: [String]) {
        #if !os(macOS)
            guard horizontalSizeClass == .regular else { return }
        #endif
        if let current = selectedDeviceKey, keys.contains(current) { return }
        selectedDeviceKey = keys.first
    }

    func handleDemoSettingsArg() {
        let args = ProcessInfo.processInfo.arguments
        let env = ProcessInfo.processInfo.environment
        let target: String? = if args.contains("--demo-settings-about") {
            "about"
        } else if args.contains("--demo-settings-diagnostics") {
            "diagnostics"
        } else if args.contains("--demo-settings-storage") {
            "storage"
        } else if args.contains("--demo-settings-general") {
            "general"
        } else {
            env["BONJOURSCANNER_DEMO_SETTINGS"]?.lowercased()
        }
        guard let target else { return }
        if let matched = SettingsSection.allCases.first(where: { $0.rawValue.lowercased() == target }) {
            settingsInitialSection = matched
        }
        isSettingsPresented = true
    }

    func clearFilters() {
        searchText = ""
        presenceFilter = .all
        selectedDeviceType = nil
        selectedVendor = nil
    }

    var statusDotColor: Color {
        if appModel.isDemoMode { return .orange }
        return appModel.isPaused ? .orange : AppTheme.accent
    }

    var statusSummaryText: String {
        if appModel.isDemoMode { return "Synthetic fixture session" }
        if appModel.isPaused { return "Discovery paused" }
        return appModel.bonjourService.getDiscoveryStatus()
    }

    var storageBadgeText: String {
        if appModel.isDemoMode { return "Demo" }
        return appModel.isICloudAvailable ? "iCloud" : "Local"
    }
}
