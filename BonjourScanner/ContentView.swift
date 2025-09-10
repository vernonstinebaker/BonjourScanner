import SwiftUI

struct ContentView: View {
    @StateObject private var scanner = BonjourScanner()
    @StateObject private var devicesViewModel: DevicesViewModel
    @StateObject private var networkInfo = NetworkInfoService() // added network info provider
    @State private var selectedDeviceKey: String? = nil
    @State private var isSearchPresented = false

    private let accentGreen = Color(red: 0/255, green: 235/255, blue: 150/255)
    private let cardBackground = Color(red: 28/255, green: 33/255, blue: 51/255).opacity(0.62)
    private let backgroundGradient = LinearGradient(
        colors: [Color(red: 8/255, green: 10/255, blue: 26/255), Color(red: 18/255, green: 20/255, blue: 36/255)],
        startPoint: .top, endPoint: .bottom
    )

    init() {
        let scanner = BonjourScanner()
        self._scanner = StateObject(wrappedValue: scanner)
        self._devicesViewModel = StateObject(wrappedValue: DevicesViewModel(scanner: scanner))
    }

    var body: some View {
        ZStack(alignment: .top) {
            backgroundGradient.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                header
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        if devicesViewModel.devices.isEmpty {
                            Text("No devices discovered yet. (Give it a few seconds)")
                                .foregroundStyle(.secondary)
                                .padding(.top, 40)
                        }
                        ForEach(devicesViewModel.filteredKeys, id: \.self) { key in
                            if let device = devicesViewModel.devices[key] {
                                DeviceCardView(scanner: scanner, device: device, accentGreen: accentGreen, cardBackground: cardBackground)
                                    .padding(.horizontal)
                                    .onTapGesture { selectedDeviceKey = key }
                            }
                        }
                        Color.clear.frame(height: 140)
                    }.padding(.top, 6)
                }
            }.padding(.horizontal, 6)
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .bottomTrailing) {
                    bottomStats
                    Circle()
                        .fill(LinearGradient(colors: [Color.black.opacity(0.85), Color.black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 92, height: 92)
                        .shadow(color: Color.black.opacity(0.6), radius: 20, x: 6, y: 6)
                        .offset(x: -24, y: -18)
                }
            }
        }
        .sheet(isPresented: Binding(get: { selectedDeviceKey != nil }, set: { if !$0 { selectedDeviceKey = nil } })) {
            if let key = selectedDeviceKey, let device = scanner.devices[key] {
                DeviceDetailView(scanner: scanner, deviceKey: key, device: device)
            } else { Text("Device not found") }
        }
        .sheet(isPresented: $isSearchPresented) { searchSheet }
        .onAppear { scanner.startBrowsing() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Network Scanner")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.white)
                HStack(spacing: 18) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle().stroke(accentGreen, lineWidth: 2).frame(width: 26, height: 26)
                            Image(systemName: "globe").foregroundColor(accentGreen)
                        }
                        Text(networkInfo.ssid.isEmpty ? "—" : networkInfo.ssid)
                            .foregroundColor(.gray)
                            .font(.subheadline)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    HStack(spacing: 10) {
                        Image(systemName: "waveform.path.ecg").foregroundColor(accentGreen)
                        Text(networkInfo.primaryIPAddress)
                            .foregroundColor(.gray)
                            .font(.subheadline)
                            .monospacedDigit()
                    }
                }
                // Control buttons row
                HStack(spacing: 12) {
                    Button(action: { scanner.isPaused ? scanner.resume() : scanner.pause() }) {
                        Label(scanner.isPaused ? "Resume" : "Pause", systemImage: scanner.isPaused ? "play.fill" : "pause.fill")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    Button(action: { scanner.refresh() }) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer()
            VStack(spacing: 14) {
                Button { isSearchPresented = true } label: {
                    Image(systemName: "magnifyingglass")
                        .resizable().scaledToFit().frame(width: 22, height: 22)
                        .foregroundColor(.white)
                        .padding(18)
                        .background(accentGreen)
                        .clipShape(Circle())
                        .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 8)
                }
            }
            .padding(.top, 6)
        }.padding(.horizontal).padding(.top, 22)
    }

    private var bottomStats: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color.white.opacity(0.03)).frame(height: 1)
                .padding(.horizontal, 6).padding(.bottom, 8)
            HStack(spacing: 0) {
                StatView(number: devicesViewModel.deviceCount, title: "Devices", accentGreen: accentGreen).frame(maxWidth: .infinity)
                Divider().background(Color.white.opacity(0.03)).frame(height: 60)
                StatView(number: devicesViewModel.onlineCount, title: "Online", accentGreen: accentGreen).frame(maxWidth: .infinity)
                Divider().background(Color.white.opacity(0.03)).frame(height: 60)
                StatView(number: devicesViewModel.serviceCount, title: "Services", accentGreen: accentGreen).frame(maxWidth: .infinity)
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
#if canImport(UIKit)
                    TextField("Search devices, IPs, MAC, services...", text: $devicesViewModel.searchText)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
#else
                    TextField("Search devices, IPs, MAC, services...", text: $devicesViewModel.searchText)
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
                                        devicesViewModel.selectedDeviceType = type
                                    }
                                }
                                if devicesViewModel.selectedDeviceType != nil {
                                    Button("Clear Filter") {
                                        devicesViewModel.selectedDeviceType = nil
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(devicesViewModel.selectedDeviceType ?? "Device Type")
                                    Image(systemName: "chevron.down")
                                }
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
                                        devicesViewModel.selectedVendor = vendor
                                    }
                                }
                                if devicesViewModel.selectedVendor != nil {
                                    Button("Clear Filter") {
                                        devicesViewModel.selectedVendor = nil
                                    }
                                }
                            } label: {
                                HStack {
                                    Text(devicesViewModel.selectedVendor ?? "Vendor")
                                    Image(systemName: "chevron.down")
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.05))
                                .cornerRadius(8)
                            }
                        }

                        if devicesViewModel.selectedDeviceType != nil || devicesViewModel.selectedVendor != nil {
                            Button("Clear All") {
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
                        if let device = devicesViewModel.devices[key] {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(device.hostname).font(.headline)
                                    if let ip = device.ips.sorted().first { Text(ip).font(.caption).foregroundColor(.gray) }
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
#if os(iOS)
                ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { isSearchPresented = false } }
#else
                ToolbarItem(placement: .automatic) { Button("Done") { isSearchPresented = false } }
#endif
            }
        }
    }
}

// MARK: - Device Card
fileprivate struct DeviceCardView: View {
    let scanner: BonjourScanner
    let device: BonjourScanner.Device
    let accentGreen: Color
    let cardBackground: Color
    @StateObject private var viewModel: DeviceDetailViewModel

    init(scanner: BonjourScanner, device: BonjourScanner.Device, accentGreen: Color, cardBackground: Color) {
        self.scanner = scanner
        self.device = device
        self.accentGreen = accentGreen
        self.cardBackground = cardBackground
        self._viewModel = StateObject(wrappedValue: DeviceDetailViewModel(device: device))
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: [Color(red: 6/255, green: 42/255, blue: 40/255), Color(red: 10/255, green: 28/255, blue: 32/255)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 70, height: 70)
                    .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 6)
                Image(systemName: viewModel.iconName)
                    .foregroundColor(accentGreen)
                    .font(.system(size: 30, weight: .semibold))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(cleanHostname)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)
                if let type = device.deviceType { Text(type).font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.82)) }
                if let ip = device.ips.sorted().first { Text(ip).foregroundColor(accentGreen).font(.system(size: 15, weight: .medium)) }
                HStack(spacing: 6) {
                    Text(device.mac ?? "Unknown MAC")
                    if let vendor = device.vendor, !vendor.isEmpty { Text("•"); Text(vendor) }
                }
                .font(.system(size: 11)).foregroundColor(Color.gray.opacity(0.8)).lineLimit(1).truncationMode(.tail)
                servicePills
            }
            Spacer()
            Circle().fill(accentGreen).frame(width: 14, height: 14)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24).fill(cardBackground))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.035), lineWidth: 1))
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
                FlowLayout(data: pillLabels, spacing: 4, lineSpacing: 4) { label in
                    let baseLabel = label.hasPrefix("+") ? label : (label.components(separatedBy: " ×").first ?? label)
                    Text(label)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(label.hasPrefix("+") ? Color.white.opacity(0.06) : chipColor(for: baseLabel))
                        .clipShape(Capsule())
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
    let scanner: BonjourScanner
    let deviceKey: String
    let device: BonjourScanner.Device
    @StateObject private var viewModel: DeviceDetailViewModel

    init(scanner: BonjourScanner, deviceKey: String, device: BonjourScanner.Device) {
        self.scanner = scanner
        self.deviceKey = deviceKey
        self.device = device
        self._viewModel = StateObject(wrappedValue: DeviceDetailViewModel(device: device))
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
#if os(iOS)
                ToolbarItem(placement: .navigationBarTrailing) { Button("Close") { dismissSheet() } }
#else
                ToolbarItem(placement: .automatic) { Button("Close") { dismissSheet() } }
#endif
            }
        }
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
                HStack(spacing: 6) {
                    Text(device.mac ?? "Unknown MAC")
                    if let vendor = device.vendor { Text("•"); Text(vendor) }
                }.font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            // Online status indicator
            Circle()
                .fill(viewModel.isOnline ? Color.green : Color.gray)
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

    private func dismissSheet() {
        #if canImport(UIKit)
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }?
            .rootViewController?
            .dismiss(animated: true)
        #endif
    }
}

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

// Left-aligned wrapping layout for pills
fileprivate struct FlowLayout<Data: RandomAccessCollection, Content: View>: View where Data.Element: Hashable {
    let data: Data
    let spacing: CGFloat
    let lineSpacing: CGFloat
    let content: (Data.Element) -> Content

    init(data: Data, spacing: CGFloat = 6, lineSpacing: CGFloat = 6, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.spacing = spacing
        self.lineSpacing = lineSpacing
        self.content = content
    }

    var body: some View {
        GeometryReader { geo in
            self.generate(in: geo.size.width)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func generate(in availableWidth: CGFloat) -> some View {
        var lines: [[Data.Element]] = [[]]
        var currentLineWidth: CGFloat = 0
        let horizontalPadding: CGFloat = 16
        data.forEach { item in
            let label = String(describing: item)
            let estimated = estimateWidth(for: label) + horizontalPadding
            if currentLineWidth + estimated + (lines.last!.isEmpty ? 0 : spacing) > availableWidth {
                lines.append([item])
                currentLineWidth = estimated
            } else {
                if lines.last!.isEmpty {
                    lines[lines.count - 1].append(item)
                    currentLineWidth = estimated
                } else {
                    lines[lines.count - 1].append(item)
                    currentLineWidth += estimated + spacing
                }
            }
        }
        return VStack(alignment: .leading, spacing: lineSpacing) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(spacing: spacing) {
                    ForEach(line, id: \.self) { item in
                        content(item)
                    }
                }
            }
        }
    }

    // Simple mono-width-ish estimation for 10pt medium system font
    private func estimateWidth(for text: String) -> CGFloat {
        // Approx: average 6px per char at 10pt weight medium + baseline fudge
        let count = text.count
        return CGFloat(count) * 6.0
    }
}

#Preview { ContentView() }
