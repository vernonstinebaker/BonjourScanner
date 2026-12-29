import BonjourCore
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var appModel: AppModel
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

    // MARK: - List Model Delegation
    private var listModel: DeviceListModel {
        DeviceListModel(
            devices: appModel.devices,
            searchText: searchText,
            selectedDeviceType: selectedDeviceType,
            selectedVendor: selectedVendor
        )
    }

    private var filteredDevices: [String: Device] { listModel.filteredDevices }
    private var filteredKeys: [String] { listModel.filteredKeys }
    private var availableDeviceTypes: [String] { listModel.availableDeviceTypes }
    private var availableVendors: [String] { listModel.availableVendors }
    private var deviceCount: Int { listModel.deviceCount }
    private var onlineCount: Int { listModel.onlineCount }
    private var serviceCount: Int { listModel.serviceCount }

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
                                    DeviceCardView(device: device, accentGreen: accentGreen, cardBackground: cardBackground, maxVisible: appModel.servicePillMaxVisible)
                                        .padding(.horizontal)
                                        .onTapGesture { selectedDeviceKey = key }
                                }
                            }
                            Color.clear.frame(height: 140)
                        }
                    }
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, 6)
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
        .sheet(isPresented: $isSettingsPresented) { SettingsView(isPresented: $isSettingsPresented).environmentObject(appModel) }
        .onReceive(NotificationCenter.default.publisher(for: .showSettingsRequested)) { _ in
            isSettingsPresented = true
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Network Scanner")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.white)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "icloud").foregroundColor(accentGreen)
                        Text("iCloud Enabled")
                            .foregroundColor(.gray)
                            .font(.caption)
                    }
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
                HStack(spacing: 12) {
                    Button(action: { appModel.togglePauseResume() }) {
                        Label(appModel.isPaused ? "Resume" : "Pause", systemImage: appModel.isPaused ? "play.fill" : "pause.fill")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.white.opacity(0.08))
                            .foregroundColor(accentGreen)
                            .clipShape(Capsule())
                    }.buttonStyle(.plain)
                    Button(action: { appModel.refresh() }) {
                        Label("Refresh", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.white.opacity(0.08))
                            .foregroundColor(accentGreen)
                            .clipShape(Capsule())
                    }.buttonStyle(.plain)
                    Button(action: { appModel.saveOfflineData() }) {
                        Label("Save", systemImage: "icloud.and.arrow.up")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Color.white.opacity(0.08))
                            .foregroundColor(accentGreen)
                            .clipShape(Capsule())
                    }.buttonStyle(.plain)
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
}
