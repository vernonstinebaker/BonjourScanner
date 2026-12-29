import BonjourCore
import SwiftUI

struct DiscoveryStatusHeader: View {
    let statusDotColor: Color
    let statusSummaryText: String
    let storageBadgeText: String
    let isICloudAvailable: Bool
    let isAnimating: Bool
    let deviceCount: Int
    let onlineCount: Int
    let serviceCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 8, height: 8)
                    .symbolEffect(.pulse, isActive: isAnimating)
                    .accessibilityHidden(true)
                Text(statusSummaryText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                let badgeTint: Color = storageBadgeText == "Demo"
                    ? .orange
                    : (isICloudAvailable ? AppTheme.accent : .secondary)
                SettingsTagBadge(text: storageBadgeText, tint: badgeTint)
            }

            HStack(spacing: 8) {
                StatView(number: deviceCount, title: "Devices", systemImage: "desktopcomputer")
                StatView(number: onlineCount, title: "Online", systemImage: "wifi")
                StatView(
                    number: serviceCount,
                    title: "Services",
                    tint: .secondary,
                    systemImage: "dot.radiowaves.left.and.right"
                )
            }
        }
    }
}

struct DeviceFilterBar: View {
    @Binding var presenceFilter: PresenceFilter
    @Binding var selectedDeviceType: String?
    @Binding var selectedVendor: String?
    let availableDeviceTypes: [String]
    let availableVendors: [String]
    let hasActiveFilters: Bool
    let clearAction: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(PresenceFilter.allCases) { filter in
                    Button {
                        presenceFilter = filter
                    } label: {
                        Text(filter.rawValue)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .frame(minHeight: 28)
                            .foregroundStyle(presenceFilter == filter ? AppTheme.onAccent : .primary)
                            .background(
                                Capsule()
                                    .fill(presenceFilter == filter ? AppTheme.accent : AppTheme.surfaceBackground)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        presenceFilter == filter ? Color.clear : AppTheme.hairline,
                                        lineWidth: 1
                                    )
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(presenceFilter == filter ? .isSelected : [])
                }

                if !availableDeviceTypes.isEmpty {
                    Menu {
                        Button("All Types") { selectedDeviceType = nil }
                        Divider()
                        ForEach(availableDeviceTypes, id: \.self) { type in
                            Button(type) {
                                selectedDeviceType = selectedDeviceType == type ? nil : type
                            }
                        }
                    } label: {
                        Label(selectedDeviceType ?? "Type", systemImage: "line.3.horizontal.decrease")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 11)
                            .frame(minHeight: 28)
                            .background(Capsule().fill(AppTheme.surfaceBackground))
                            .overlay(Capsule().strokeBorder(AppTheme.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                if !availableVendors.isEmpty {
                    Menu {
                        Button("All Vendors") { selectedVendor = nil }
                        Divider()
                        ForEach(availableVendors, id: \.self) { vendor in
                            Button(vendor) {
                                selectedVendor = selectedVendor == vendor ? nil : vendor
                            }
                        }
                    } label: {
                        Label(selectedVendor ?? "Vendor", systemImage: "building.2")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 11)
                            .frame(minHeight: 28)
                            .background(Capsule().fill(AppTheme.surfaceBackground))
                            .overlay(Capsule().strokeBorder(AppTheme.hairline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                if hasActiveFilters {
                    Button("Clear", action: clearAction)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)
                        .padding(.horizontal, 8)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
        }
    }
}

struct DiscoveryEmptyStateView: View {
    let hasActiveFilters: Bool
    let isPaused: Bool
    let isDemoMode: Bool
    let clearFiltersAction: () -> Void
    let resumeAction: () -> Void
    let refreshAction: () -> Void

    var body: some View {
        if hasActiveFilters {
            ContentUnavailableView {
                Label("No Matching Devices", systemImage: "magnifyingglass")
            } description: {
                Text("Try adjusting your search text or clearing the active filters.")
            } actions: {
                Button("Clear Filters", action: clearFiltersAction)
            }
        } else if isPaused {
            ContentUnavailableView {
                Label("Discovery Paused", systemImage: "pause.circle")
            } description: {
                Text("Resume scanning to listen for Bonjour/mDNS services on the local network.")
            } actions: {
                Button("Resume Discovery", action: resumeAction)
            }
        } else if isDemoMode {
            ContentUnavailableView(
                "No Devices in Session",
                systemImage: "wifi.slash",
                description: Text(
                    "This demo session started with an empty device list. " +
                        "Launch without --demo-empty to discover devices."
                )
            )
        } else {
            ContentUnavailableView {
                Label("Scanning Local Network…", systemImage: "dot.radiowaves.left.and.right")
            } description: {
                Text("Listening for Bonjour/mDNS services. Devices appear here automatically as they respond.")
            } actions: {
                Button("Refresh Now", action: refreshAction)
            }
        }
    }
}

struct DiscoveryToolbarButtons: View {
    let isPaused: Bool
    let togglePauseAction: () -> Void
    let refreshAction: () -> Void
    let saveAction: () -> Void
    let settingsAction: () -> Void

    var body: some View {
        Button(action: togglePauseAction) {
            Label(
                isPaused ? "Resume" : "Pause",
                systemImage: isPaused ? "play.fill" : "pause.fill"
            )
        }
        .help(isPaused ? "Resume discovery (⌘P)" : "Pause discovery (⌘P)")
        .accessibilityLabel(isPaused ? "Resume discovery" : "Pause discovery")

        Button(action: refreshAction) {
            Label("Refresh", systemImage: "arrow.clockwise")
        }
        .help("Refresh devices (⌘R)")
        .accessibilityLabel("Refresh devices")

        Button(action: saveAction) {
            Label("Save", systemImage: "square.and.arrow.down")
        }
        .help("Save offline snapshot (⌘S)")
        .accessibilityLabel("Save snapshot")

        Button(action: settingsAction) {
            Label("Settings", systemImage: "gearshape")
        }
        .help("Open Settings (⌘,)")
        .accessibilityLabel("Open settings")
    }
}
