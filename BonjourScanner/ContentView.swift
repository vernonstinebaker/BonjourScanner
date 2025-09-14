import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appModel: AppModel
    // Removed DeviceStore as EnvironmentObject; use AppModel.devices snapshot per PLAN
    @State private var selectedDeviceKey: String? = nil
    @State private var isSearchPresented = false
    @State private var isSettingsPresented = false

    @State private var searchText = ""
    @State private var selectedDeviceType: String? = nil
    @State private var selectedVendor: String? = nil

    private let accentGreen = Color(red: 0/255, green: 235/255, blue: 150/255)
    private let cardBackground = Color(red: 28/255, green: 33/255, blue: 51/255).opacity(0.62)
    private let backgroundGradient = LinearGradient(
        colors: [Color(red: 8/255, green: 10/255, blue: 26/255), Color(red: 18/255, green: 20/255, blue: 36/255)],
        startPoint: .top, endPoint: .bottom
    )

    // MARK: - Computed Properties for Filtering
    private var filteredDevices: [String: Device] {
        var result = appModel.devices

        // Apply search filter
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter { _, device in
                if device.hostname.lowercased().contains(query) { return true }
                if device.ips.contains(where: { $0.lowercased().contains(query) }) { return true }
                if device.mac?.lowercased().contains(query) == true { return true }
                if device.vendor?.lowercased().contains(query) == true { return true }
                if device.deviceType?.lowercased().contains(query) == true { return true }
                return device.services.contains { service in
                    service.displayName.lowercased().contains(query) ||
                    service.name.lowercased().contains(query) ||
                    service.type.lowercased().contains(query) ||
                    String(service.port).contains(query)
                }
            }
        }

        // Apply device type filter
        if let deviceType = selectedDeviceType {
            result = result.filter { $0.value.deviceType == deviceType }
        }

        // Apply vendor filter
        if let vendor = selectedVendor {
            result = result.filter { $0.value.vendor == vendor }
        }

        return result
    }

    private var filteredKeys: [String] {
        Array(filteredDevices.keys).sorted { key1, key2 in
            let device1 = filteredDevices[key1]!
            let device2 = filteredDevices[key2]!
            return compareDevicesByIP(device1, device2)
        }
    }

    private var availableDeviceTypes: [String] {
        Set(appModel.devices.values.compactMap { $0.deviceType }).sorted()
    }

    private var availableVendors: [String] {
        Set(appModel.devices.values.compactMap { $0.vendor }).sorted()
    }

    private var deviceCount: Int { appModel.devices.count }
    private var onlineCount: Int { appModel.devices.values.filter { $0.isOnline }.count }
    private var serviceCount: Int {
        appModel.devices.values.reduce(0) { partial, device in
            let uniqueNames = Set(device.services.map { $0.displayName })
            return partial + uniqueNames.count
        }
    }

    // MARK: - IP Sorting Helpers
    private func compareDevicesByIP(_ device1: Device, _ device2: Device) -> Bool {
        let ip1 = getPrimaryIPForSorting(device1)
        let ip2 = getPrimaryIPForSorting(device2)
        return compareIPs(ip1, ip2)
    }

    private func getPrimaryIPForSorting(_ device: Device) -> String {
        let ipv4Addresses = device.ips.filter { !$0.contains(":") }

        // Prioritize private network IPs in this order:
        // 1. 192.168.x.x (most common home networks)
        // 2. 10.x.x.x (private networks)
        // 3. 172.16-31.x.x (private networks)
        // 4. Other IPs
        let prioritizedIPs = ipv4Addresses.sorted { ip1, ip2 in
            let priority1 = getIPSortPriority(ip1)
            let priority2 = getIPSortPriority(ip2)
            if priority1 != priority2 {
                return priority1 > priority2 // Higher priority first
            }
            return compareIPs(ip1, ip2) // Same priority, sort numerically
        }

        return prioritizedIPs.first ?? device.ips.sorted().first ?? ""
    }

    private func getIPSortPriority(_ ip: String) -> Int {
        if ip.hasPrefix("192.168.") {
            return 3 // Home networks - highest priority
        } else if ip.hasPrefix("10.") {
            return 2 // Private networks
        } else if ip.hasPrefix("172.") {
            let components = ip.split(separator: ".")
            if components.count >= 2, let secondOctet = Int(components[1]) {
                if secondOctet >= 16 && secondOctet <= 31 {
                    return 2 // Private networks (172.16-31.x.x)
                }
            }
            return 1 // Other 172.x.x.x
        } else if ip.hasPrefix("127.") {
            return 0 // Localhost - lowest priority
        } else if ip.hasPrefix("169.254.") {
            return 0 // Link-local - lowest priority
        } else {
            return 1 // Other IPs
        }
    }

    private func compareIPs(_ ip1: String, _ ip2: String) -> Bool {
        let parts1 = ip1.split(separator: ".").compactMap { Int($0) }
        let parts2 = ip2.split(separator: ".").compactMap { Int($0) }
        for (p1, p2) in zip(parts1, parts2) {
            if p1 != p2 {
                return p1 < p2
            }
        }
        return parts1.count < parts2.count
    }

    var body: some View {
        ZStack(alignment: .top) {
            backgroundGradient.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                header
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        if deviceCount == 0 {
                            if !searchText.isEmpty || selectedDeviceType != nil || selectedVendor != nil {
                                Text("No devices match your search criteria")
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 40)
                            } else {
                                Text("No devices discovered yet. (Give it a few seconds)")
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 40)
                            }
                        } else {
                            ForEach(filteredKeys, id: \.self) { key in
                                if let device = filteredDevices[key] {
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
            if let key = selectedDeviceKey, let device = appModel.devices[key] {
                DeviceDetailView(deviceStore: appModel.deviceStore, deviceKey: key, device: device, dismissAction: { selectedDeviceKey = nil })
            } else { Text("Device not found") }
        }
        .sheet(isPresented: $isSearchPresented) { searchSheet }
        .sheet(isPresented: $isSettingsPresented) { settingsSheet }
        .onAppear { /* AppModel already drives discovery and snapshots */ }

    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Network Scanner")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.white)

                      // Status indicators
                      VStack(alignment: .leading, spacing: 6) {
                          // iCloud sync status - simplified for now
                          HStack(spacing: 6) {
                              Image(systemName: "icloud")
                                  .foregroundColor(accentGreen)
                              Text("iCloud Enabled")
                                  .foregroundColor(.gray)
                                  .font(.caption)
                          }
                          // Bonjour discovery status
                          HStack(spacing: 6) {
                              Image(systemName: "dot.radiowaves.left.and.right")
                                  .foregroundColor(accentGreen)
                              Text(appModel.bonjourService.getDiscoveryStatus())
                                  .foregroundColor(.gray)
                                  .font(.caption2)
                                  .lineLimit(1)
                                  .truncationMode(.tail)
                          }
                      }

                      // Control buttons row
                      HStack(spacing: 12) {
                          Button(action: { appModel.togglePauseResume() }) {
                              Label(appModel.isPaused ? "Resume" : "Pause", systemImage: appModel.isPaused ? "play.fill" : "pause.fill")
                                  .font(.caption.weight(.semibold))
                                  .padding(.horizontal, 12).padding(.vertical, 6)
                                  .background(Color.white.opacity(0.08))
                                  .foregroundColor(accentGreen)
                                  .clipShape(Capsule())
                          }
                          .buttonStyle(.plain)
                          Button(action: { appModel.refresh() }) {
                              Label("Refresh", systemImage: "arrow.clockwise")
                                  .font(.caption.weight(.semibold))
                                  .padding(.horizontal, 12).padding(.vertical, 6)
                                  .background(Color.white.opacity(0.08))
                                  .foregroundColor(accentGreen)
                                  .clipShape(Capsule())
                          }
                          .buttonStyle(.plain)
                          Button(action: { appModel.saveOfflineData() }) {
                              Label("Save", systemImage: "icloud.and.arrow.up")
                                  .font(.caption.weight(.semibold))
                                  .padding(.horizontal, 12).padding(.vertical, 6)
                                  .background(Color.white.opacity(0.08))
                                  .foregroundColor(accentGreen)
                                  .clipShape(Capsule())
                          }
                           .buttonStyle(.plain)

                       }
             }
             Spacer()
              VStack(spacing: 14) {
                  Button { isSettingsPresented = true } label: {
                      Image(systemName: "gearshape")
                          .resizable().scaledToFit().frame(width: 16, height: 16)
                          .foregroundColor(accentGreen)
                  }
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
                 StatView(number: deviceCount, title: "Devices", accentGreen: accentGreen).frame(maxWidth: .infinity)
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
                        if !availableDeviceTypes.isEmpty {
                            Menu {
                                ForEach(availableDeviceTypes, id: \.self) { type in
                                    Button(type) { selectedDeviceType = selectedDeviceType == type ? nil : type }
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

                        if !availableVendors.isEmpty {
                            Menu {
                                ForEach(availableVendors, id: \.self) { vendor in
                                    Button(vendor) { selectedVendor = selectedVendor == vendor ? nil : vendor }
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
                      ForEach(filteredKeys, id: \.self) { key in
                          if let device = filteredDevices[key] {
                              HStack {
                                  VStack(alignment: .leading) {
                                      Text(device.hostname).font(.headline)
                                      if let ip = device.bestDisplayIP { Text(ip).font(.caption).foregroundColor(.gray) }
                                      if let type = device.deviceType { Text(type).font(.caption2).foregroundColor(.secondary) }

}

                                  Spacer()
                                  if let vendor = device.vendor { Text(vendor).font(.caption).foregroundColor(.secondary) }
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
            .toolbar { ToolbarItem(placement: .automatic) { Button("Done") { isSearchPresented = false } } }
        }
    }

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section(header: Text("Logging")) {
                    Picker("Log Level", selection: Binding(get: { appModel.logLevel }, set: { appModel.setLogLevel($0) })) {
                        ForEach(LoggingService.LogLevel.allCases, id: \.self) { level in
                            Text(levelName(level)).tag(level)
                        }
                    }
                }
                Section {
                    Button("Close") { isSettingsPresented = false }
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .automatic) { Button("Done") { isSettingsPresented = false } } }
        }
    }

    private func levelName(_ level: LoggingService.LogLevel) -> String {
        switch level {
        case .trace: return "Trace"
        case .debug: return "Debug"
        case .info: return "Info"
        case .warn: return "Warn"
        case .error: return "Error"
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

    private var currentDevice: Device? { deviceStore.devices[deviceKey] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    classificationSection
                    discoverySection
                    servicesSection
                    ipsSection
                    serviceStatsSection
                }
                .padding()
            }
            .navigationTitle("Device Details")
            .toolbar { ToolbarItem(placement: .automatic) { Button("Close", action: dismissAction) } }
        }
    }

    private var device: Device { viewModel.device }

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

    private var discoverySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Discovery Information").font(.headline)
            if let firstSeen = device.firstSeen {
                HStack {
                    Text("First Seen:").font(.subheadline)
                    Text(formatDate(firstSeen)).font(.subheadline).foregroundColor(.secondary)
                }
            }
            if let lastSeen = device.lastSeen {
                HStack {
                    Text("Last Seen:").font(.subheadline)
                    Text(formatDate(lastSeen)).font(.subheadline).foregroundColor(.secondary)
                }
            }
            if let discoveryMethod = device.discoveryMethod {
                HStack {
                    Text("Discovered via:").font(.subheadline)
                    Text(discoveryMethod.rawValue).font(.subheadline).foregroundColor(.secondary)
                }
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

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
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
