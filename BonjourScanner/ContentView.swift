import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appCoordinator: AppCoordinator
    @StateObject private var devicesViewModel: DevicesViewModel
    @State private var selectedDeviceKey: String? = nil
    @State private var isSearchPresented = false
    @State private var showErrorAlert = false
    @State private var searchText = ""
    @State private var selectedDeviceType: String? = nil
    @State private var selectedVendor: String? = nil

    private let accentGreen = Color(red: 0/255, green: 235/255, blue: 150/255)
    private let cardBackground = Color(red: 28/255, green: 33/255, blue: 51/255).opacity(0.62)
    private let backgroundGradient = LinearGradient(
        colors: [Color(red: 8/255, green: 10/255, blue: 26/255), Color(red: 18/255, green: 20/255, blue: 36/255)],
        startPoint: .top, endPoint: .bottom
    )

    init() {
        // Create devices view model with appCoordinator's deviceStore
        // Note: This will be replaced when the environment object is available
        let tempLogger = LoggingService.Logger(maxSize: 400)
        let tempLoggingCoordinator = LoggingCoordinator(logger: tempLogger) { _ in }
        let tempDeviceStore = DeviceStore(repository: DeviceRepository.Repository(), loggingCoordinator: tempLoggingCoordinator)
        let tempViewModel = DevicesViewModel(deviceStore: tempDeviceStore)
        self._devicesViewModel = StateObject(wrappedValue: tempViewModel)
    }

    var body: some View {
        ZStack(alignment: .top) {
            backgroundGradient.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                if appCoordinator.currentError != nil {
                    errorBanner
                }
                header
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                         // Use filtered devices if we have live devices, otherwise use offline devices
                  if devicesViewModel.filteredDevices.isEmpty {
                            if devicesViewModel.isOfflineMode {
                                Text("No offline devices available")
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 40)
                             } else if !devicesViewModel.searchText.isEmpty || devicesViewModel.selectedDeviceType != nil || devicesViewModel.selectedVendor != nil {
                                 Text("No devices match your search criteria")
                                     .foregroundStyle(.secondary)
                                     .padding(.top, 40)
                             } else if devicesViewModel.isOfflineMode {
                                 Text("No offline devices available")
                                     .foregroundStyle(.secondary)
                                     .padding(.top, 40)
                             } else {
                                 Text("No devices discovered yet. (Give it a few seconds)")
                                     .foregroundStyle(.secondary)
                                     .padding(.top, 40)
                             }
                            } else {
                                ForEach(devicesViewModel.filteredKeys, id: \.self) { key in
                                    if let device = devicesViewModel.filteredDevices[key] {
                                         DeviceCardView(device: device, accentGreen: accentGreen, cardBackground: cardBackground)
                                            .padding(.horizontal)
                                            .onTapGesture { selectedDeviceKey = key }
                                    }
                                }
                               Color.clear.frame(height: 140)
                           }
                       }.padding(.top, 6)
                }
            }.padding(.horizontal, 6)
            VStack(spacing: 0) {
                Spacer()
                bottomStats
            }
        }
        .sheet(isPresented: Binding(get: { selectedDeviceKey != nil }, set: { if !$0 { selectedDeviceKey = nil } })) {
            if let key = selectedDeviceKey {
                // Try filtered devices first (for search results), then fall back to all devices
                let device = devicesViewModel.filteredDevices[key] ?? appCoordinator.deviceStore.devices[key]
                if let device = device {
                    DeviceDetailView(deviceStore: appCoordinator.deviceStore, deviceKey: key, device: device, dismissAction: { selectedDeviceKey = nil })
                } else { Text("Device not found") }
            } else { Text("Device not found") }
        }
        .sheet(isPresented: $isSearchPresented) { searchSheet }
        .alert(isPresented: $showErrorAlert) {
            Alert(
                title: Text("Network Error"),
                message: Text(appCoordinator.currentError?.errorDescription ?? "An unknown error occurred"),
                primaryButton: .default(Text("Retry")) {
                    retryLastOperation()
                },
                secondaryButton: .cancel {
                    appCoordinator.currentError = nil
                }
             )
        }
        .onAppear {
            // Update devices view model with the correct device store from environment
            devicesViewModel.updateDeviceStore(appCoordinator.deviceStore)

            // Sync local state with devicesViewModel
            searchText = devicesViewModel.searchText
            selectedDeviceType = devicesViewModel.selectedDeviceType
            selectedVendor = devicesViewModel.selectedVendor
        }

    }

    private var errorBanner: some View {
        VStack {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                    .font(.system(size: 16))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Network Issue")
                        .font(.subheadline)
                        .foregroundColor(.white)
                        .fontWeight(.semibold)

                    if let error = appCoordinator.currentError {
                        Text(error.errorDescription ?? "Unknown error")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(2)
                    }
                }

                Spacer()

                Button(action: {
                    showErrorAlert = true
                }) {
                    Text("Details")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.2))
                        .cornerRadius(6)
                }
            }
            .padding(12)
            .background(Color.orange.opacity(0.1))
            .cornerRadius(8)
            .padding(.horizontal)

            Spacer()
        }
    }

    private func retryLastOperation() {
        // For now, just restart the discovery pipeline
        appCoordinator.refresh()
        appCoordinator.currentError = nil
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Network Scanner")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.white)
                     // COMMENTED OUT: Network info display disabled for performance
                     /*
                     HStack(spacing: 18) {
                         HStack(spacing: 10) {
                             Image(systemName: "waveform.path.ecg").foregroundColor(accentGreen)
                             Text(networkInfo.primaryIPAddress)
                                 .foregroundColor(.gray)
                                 .font(.subheadline)
                                 .monospacedDigit()
                         }
                     }
                     */

                     // Status indicators
                     VStack(alignment: .leading, spacing: 6) {
                         // Offline mode indicator
                         if devicesViewModel.isOfflineMode {
                             HStack(spacing: 6) {
                                 Image(systemName: "icloud.and.arrow.down")
                                     .foregroundColor(.orange)
                                 Text("Offline")
                                     .foregroundColor(.orange)
                                     .font(.caption)
                             }
                         }
                         // iCloud sync status
                         if devicesViewModel.iCloudAvailable {
                             HStack(spacing: 6) {
                                 Image(systemName: "icloud")
                                     .foregroundColor(accentGreen)
                                 if let lastSync = devicesViewModel.lastSyncDate {
                                     Text("Synced \(lastSync.formatted(.relative(presentation: .named)))")
                                         .foregroundColor(.gray)
                                         .font(.caption)
        }
    }
                      }

                     // Control buttons row
                     HStack(spacing: 12) {
                         Button(action: {
                             appCoordinator.togglePauseResume()
                         }) {
                             Label(appCoordinator.isPaused ? "Resume" : "Pause", systemImage: appCoordinator.isPaused ? "play.fill" : "pause.fill")
                                 .font(.caption.weight(.semibold))
                                 .padding(.horizontal, 12).padding(.vertical, 6)
                                 .background(Color.white.opacity(0.08))
                                 .foregroundColor(accentGreen)
                                 .clipShape(Capsule())
                         }
                         .buttonStyle(.plain)
                         Button(action: {
                             appCoordinator.refresh()
                         }) {
                             Label("Refresh", systemImage: "arrow.clockwise")
                                 .font(.caption.weight(.semibold))
                                 .padding(.horizontal, 12).padding(.vertical, 6)
                                 .background(Color.white.opacity(0.08))
                                 .foregroundColor(accentGreen)
                                 .clipShape(Capsule())
                         }
                         .buttonStyle(.plain)
                       }
                   }
             }
             Spacer()
             VStack(spacing: 14) {
                 Button { isSearchPresented = true } label: {
                     Image(systemName: "magnifyingglass")
                         .resizable().scaledToFit().frame(width: 16, height: 16)
                         .foregroundColor(accentGreen)
                 }
             }
             .padding(.top, 6)
         }
         .padding(.horizontal)
         .padding(.top, 22)
     }

    private var bottomStats: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.white.opacity(0.03)).frame(height: 1)
                .padding(.horizontal, 6).padding(.bottom, 8)
             HStack(spacing: 0) {
                  let deviceCount = devicesViewModel.deviceCount
                  let onlineCount = devicesViewModel.onlineCount
                  let serviceCount = devicesViewModel.serviceCount

                StatView(number: deviceCount, title: devicesViewModel.isOfflineMode ? "Offline" : "Devices", accentGreen: accentGreen).frame(maxWidth: .infinity)
                Divider().background(Color.white.opacity(0.03)).frame(height: 60)
                StatView(number: onlineCount, title: "Online", accentGreen: accentGreen).frame(maxWidth: .infinity)
                Divider().background(Color.white.opacity(0.03)).frame(height: 60)
                StatView(number: serviceCount, title: "Services", accentGreen: accentGreen).frame(maxWidth: .infinity)
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 18)
            .background(LinearGradient(colors: [Color.black.opacity(0.12), Color.black.opacity(0.28)], startPoint: .top, endPoint: .bottom))
        }.frame(maxHeight: .infinity, alignment: .bottom)
    }

    private var searchSheet: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.gray)
                    TextField("Search devices, IPs, MAC, services...", text: $searchText)
                        .onChange(of: searchText) { _, newValue in
                            devicesViewModel.searchText = newValue
                        }
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                        #endif
                }
                .padding(12)
                .background(Color.white.opacity(0.03))
                .cornerRadius(12)
                .padding()

                // Filter controls
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if !devicesViewModel.availableDeviceTypes.isEmpty {
                            Menu {
                                ForEach(devicesViewModel.availableDeviceTypes, id: \.self) { type in
                                    Button(type) {
                                        selectedDeviceType = selectedDeviceType == type ? nil : type
                                        devicesViewModel.selectedDeviceType = selectedDeviceType
                                    }
                                }
                            } label: {
                                Label(selectedDeviceType ?? "Device Type", systemImage: "desktopcomputer")
                                    .font(.caption)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.05))
                                    .cornerRadius(8)
                            }
                        }

                        if !devicesViewModel.availableVendors.isEmpty {
                            Menu {
                                ForEach(devicesViewModel.availableVendors, id: \.self) { vendor in
                                    Button(vendor) {
                                        selectedVendor = selectedVendor == vendor ? nil : vendor
                                        devicesViewModel.selectedVendor = selectedVendor
                                    }
                                }
                            } label: {
                                Label(selectedVendor ?? "Vendor", systemImage: "building.2")
                                    .font(.caption)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.05))
                                    .cornerRadius(8)
                            }
                        }

                        if selectedDeviceType != nil || selectedVendor != nil {
                            Button("Clear All") {
                                selectedDeviceType = nil
                                selectedVendor = nil
                                devicesViewModel.clearFilters()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.red.opacity(0.2))
                            .foregroundColor(.red)
                            .cornerRadius(8)
                        }
                    }
                    .padding(.horizontal)
                }

                List {
                     ForEach(devicesViewModel.filteredKeys, id: \.self) { key in
                         if let device = devicesViewModel.filteredDevices[key] {
                             HStack {
                                 VStack(alignment: .leading) {
                                     Text(device.hostname).font(.headline)
                                     if let ip = device.bestDisplayIP { Text(ip).font(.caption).foregroundColor(.gray) }
                                     if let type = device.deviceType { Text(type).font(.caption2).foregroundColor(.secondary) }
                                 }
                                 Spacer()
                                 if let vendor = device.vendor {
                                     Text(vendor).font(.caption).foregroundColor(.secondary)
                                 }
                             }
                             .contentShape(Rectangle())
                             .onTapGesture {
                                 isSearchPresented = false
                                 DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { selectedDeviceKey = key }
                             }
                         }
                     }
                }
            }
            .navigationTitle("Search & Filter")
            .toolbar {
                ToolbarItem(placement: .automatic) { Button("Done") { isSearchPresented = false } }
            }
        }
    }
}

// MARK: - Device Card
fileprivate struct DeviceCardView: View {
    let device: Device
    let accentGreen: Color
    let cardBackground: Color

    init(device: Device, accentGreen: Color, cardBackground: Color) {
        self.device = device
        self.accentGreen = accentGreen
        self.cardBackground = cardBackground
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: [Color(red: 6/255, green: 42/255, blue: 40/255), Color(red: 10/255, green: 28/255, blue: 32/255)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 70, height: 70)
                    .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 6)
                 Image(systemName: iconName)
                     .foregroundColor(accentGreen)
                     .font(.system(size: 30, weight: .semibold))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(cleanHostname)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)
                if let type = device.deviceType { Text(type).font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.82)) }
                if let ip = device.bestDisplayIP { Text(ip).foregroundColor(accentGreen).font(.system(size: 15, weight: .medium)) }
                 VStack(alignment: .leading, spacing: 2) {
                     if let vendor = device.vendor, !vendor.isEmpty {
                         Text(vendor)
                             .font(.system(size: 11, weight: .medium))
                             .foregroundColor(.white)
                             .lineLimit(1)
                             .truncationMode(.tail)
                     }
                     Text(device.mac ?? "Unknown MAC")
                         .font(.system(size: 11))
                         .foregroundColor(Color.gray.opacity(0.8))
                         .lineLimit(1)
                         .truncationMode(.tail)
                 }
                servicePills
            }
            Spacer()
            Circle().fill(device.isOnline ? accentGreen : Color.red).frame(width: 14, height: 14)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24).fill(cardBackground))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.035), lineWidth: 1))
    }

    private var iconName: String {
        let type = device.deviceType?.lowercased() ?? ""
        switch true {
        case type.contains("homepod"): return "homepod"
        case type.contains("iphone"): return "iphone"
        case type.contains("ipad"): return "ipad"
        case type.contains("macbook"): return "laptopcomputer"
        case type.contains("imac"): return "desktopcomputer"
        case type.contains("mac mini"): return "macmini"
        case type.contains("apple tv"): return "appletv"
        case type.contains("router") || type.contains("gateway"): return "wifi.router"
        case type.contains("printer"): return "printer"
        case type.contains("tv") || type.contains("television"): return "tv"
        case type.contains("speaker") || type.contains("audio"): return "speaker.wave.2"
        case type.contains("camera"): return "camera"
        case type.contains("phone"): return "phone"
        case type.contains("computer") || type.contains("pc"): return "desktopcomputer"
        case type.contains("laptop"): return "laptopcomputer"
        default: return "wifi"
        }
    }

    private var servicePills: some View {
        // Pre-compute data outside of ViewBuilder to avoid control-flow build errors
        let servicesEmpty = device.services.isEmpty
        let grouped: [String: [ServiceInfo]] = servicesEmpty ? [:] : Dictionary(grouping: device.services) { $0.displayName }
        var pillLabels: [String] = []
        if !servicesEmpty {
            let sortedNames = grouped.keys.sorted()
            for name in sortedNames { // safe here (not inside builder)
                if let list = grouped[name] {
                    pillLabels.append(list.count > 1 ? "\(name) ×\(list.count)" : name)
                }
            }
            let overflow = pillLabels.count > 8 ? pillLabels.count - 8 : 0
            if overflow > 0 { pillLabels = Array(pillLabels.prefix(8)) + ["+\(overflow)"] }
        }
        return Group {
            if !servicesEmpty {
                HStack(spacing: 4) {
                    ForEach(pillLabels, id: \.self) { label in
                        let baseLabel = label.hasPrefix("+") ? label : (label.components(separatedBy: " ×").first ?? label)
                        Text(label)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(label.hasPrefix("+") ? Color.white.opacity(0.06) : chipColor(for: baseLabel))
                            .clipShape(Capsule())
                    }
                }
                .padding(.top, 4)
            }
        }
    }

    private var cleanHostname: String {
        var h = device.hostname
        if h.hasSuffix(".local.") { h.removeLast(7) } else if h.hasSuffix(".local") { h.removeLast(6) }
        return h
    }

    private func chipColor(for label: String) -> Color {
        let l = label.lowercased()
        switch true {
        case l.hasPrefix("ssh"): return Color(red: 190/255, green: 80/255, blue: 80/255)
        case l.hasPrefix("https") || l.contains("https alt"): return Color(red: 44/255, green: 97/255, blue: 170/255)
        case l.hasPrefix("http"): return Color(red: 44/255, green: 97/255, blue: 170/255).opacity(0.85)
        case l.hasPrefix("dns"): return Color(red: 120/255, green: 80/255, blue: 160/255)
        case l.hasPrefix("dhcp"): return Color.gray.opacity(0.30)
        case l.hasPrefix("smb"): return Color(red: 40/255, green: 120/255, blue: 80/255)
        case l.hasPrefix("airplay audio"): return Color(red: 100/255, green: 149/255, blue: 237/255).opacity(0.75)
        case l.hasPrefix("airplay"): return Color(red: 100/255, green: 149/255, blue: 237/255)
        case l.hasPrefix("homekit") || l.hasPrefix("homepod"): return Color(red: 255/255, green: 149/255, blue: 0/255)
        case l.hasPrefix("printer") || l == "ipp": return Color(red: 75/255, green: 75/255, blue: 130/255)
        case l.hasPrefix("mi io"): return Color.orange
        case l.hasPrefix("chromecast"): return Color(red: 219/255, green: 68/255, blue: 55/255)
        case l.hasPrefix("spotify"): return Color(red: 29/255, green: 185/255, blue: 84/255)
        case l.hasPrefix(":"): return Color.gray.opacity(0.5)
        default: return Color.white.opacity(0.08)
        }
    }
}

// MARK: - Detail View
fileprivate struct DeviceDetailView: View {
    let deviceStore: DeviceStore
    let deviceKey: String
    let dismissAction: () -> Void
    @StateObject private var viewModel: DeviceDetailViewModel

    init(deviceStore: DeviceStore, deviceKey: String, device: Device, dismissAction: @escaping () -> Void) {
        self.deviceStore = deviceStore
        self.deviceKey = deviceKey
        self.dismissAction = dismissAction
        self._viewModel = StateObject(wrappedValue: DeviceDetailViewModel(deviceStore: deviceStore, deviceKey: deviceKey, initialDevice: device))
    }

    private var currentDevice: Device? {
        deviceStore.devices[deviceKey]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    classificationSection
                    servicesSection
                    ipsSection
                    serviceStatsSection
                }
                .padding()
            }
            .navigationTitle("Device Details")
            .toolbar {
                ToolbarItem(placement: .automatic) { Button("Close", action: dismissAction) }
            }
        }
    }

    private var device: Device {
        viewModel.device
    }

    private var header: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 14).fill(Color.black.opacity(0.15))
                .frame(width: 72, height: 72)
                .overlay(Image(systemName: viewModel.iconName).foregroundColor(.green))
            VStack(alignment: .leading, spacing: 6) {
                Text(viewModel.cleanHostname).font(.title2).bold()
                if let type = device.deviceType {
                    Text(type).font(.subheadline).foregroundColor(.primary.opacity(0.85))
                }
                if let ip = viewModel.primaryIPAddress {
                    Text(ip).foregroundColor(.green).font(.callout)
                }
                 VStack(alignment: .leading, spacing: 4) {
                     if let vendor = device.vendor, !vendor.isEmpty {
                         Text(vendor)
                             .font(.caption)
                             .foregroundColor(.primary)
                     }
                     Text(device.mac ?? "Unknown MAC")
                         .font(.caption)
                         .foregroundColor(.secondary)
                 }
            }
            Spacer()
            // Online status indicator
            Circle()
                .fill(viewModel.isOnline ? Color.green : Color.red)
                .frame(width: 12, height: 12)
        }
    }

    private var classificationSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Classification").font(.headline)
            HStack {
                Text("Type:").font(.subheadline)
                Text(viewModel.classificationInfo.deviceType ?? "Unknown")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Text(viewModel.classificationInfo.confidence.description)
                    .font(.caption)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.2))
                    .cornerRadius(8)
            }
            if let reasoning = viewModel.classificationInfo.reasoning {
                Text("Reason: \(reasoning)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var servicesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Services").font(.headline)

            if device.services.isEmpty {
                Text("None discovered").font(.caption).foregroundColor(.secondary)
            } else {
                // Services by category
                ForEach(ServiceCategory.allCases, id: \.self) { category in
                    if let services = viewModel.servicesByCategory[category], !services.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(category.rawValue)
                                .font(.subheadline)
                                .foregroundColor(.secondary)

                            ForEach(services, id: \.self) { service in
                                HStack {
                                    Text("•")
                                    Text(service.displayName)
                                        .font(.caption)
                                    Text(":\(service.port)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text(service.type)
                                        .font(.caption2)
                                        .foregroundColor(.secondary.opacity(0.7))
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private var ipsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("IP Addresses").font(.headline)
            ForEach(viewModel.allIPAddresses, id: \.self) { ip in
                Text(ip).font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private var serviceStatsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Service Statistics").font(.headline)
            HStack {
                VStack(alignment: .leading) {
                    Text("Total Services").font(.caption)
                    Text("\(viewModel.serviceStats.totalCount)").font(.title3).bold()
                }
                Spacer()
                VStack(alignment: .leading) {
                    Text("Unique Types").font(.caption)
                    Text("\(viewModel.serviceStats.uniqueTypes)").font(.title3).bold()
                }
                Spacer()
                if let portRange = viewModel.serviceStats.portRange {
                    VStack(alignment: .leading) {
                        Text("Port Range").font(.caption)
                        Text("\(portRange.min)-\(portRange.max)").font(.title3).bold()
                    }
                }
            }
        }
    }

    private var cleanHostname: String {
        var h = device.hostname
        if h.hasSuffix(".local.") { h.removeLast(7) } else if h.hasSuffix(".local") { h.removeLast(6) }
        return h
    }
    private var iconName: String {
        let type = device.deviceType?.lowercased() ?? ""
        switch true {
        case type.contains("homepod"): return "homepod"
        case type.contains("iphone"): return "iphone"
        case type.contains("ipad"): return "ipad"
        case type.contains("macbook"): return "laptopcomputer"
        case type.contains("imac"): return "desktopcomputer"
        case type.contains("mac mini"): return "macmini"
        case type.contains("apple tv"): return "appletv"
        default: return "wifi"
        }
    }
}

// MARK: - Stat View
fileprivate struct StatView: View {
    let number: Int
    let title: String
    let accentGreen: Color

    var body: some View {
        VStack(spacing: 6) {
            Text("\(number)").font(.system(size: 34, weight: .bold)).foregroundColor(accentGreen)
            Text(title).font(.subheadline).foregroundColor(.gray)
        }.padding(.vertical, 6)
    }
}

// #Preview {
//     ContentView()
// }
