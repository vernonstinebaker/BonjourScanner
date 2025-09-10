//
//  ContentView.swift
//  BonjourScanner
//
//  Created by Vernon Stinebaker on 9/9/25.
//

import SwiftUI

struct ContentView: View {
    // Use the BonjourScanner as a single source of truth for discovered devices
    @StateObject private var scanner = BonjourScanner()

    // UI state
    @State private var selectedDeviceKey: String? = nil
    @State private var isSearchPresented: Bool = false
    @State private var searchText: String = ""

    // Palette tuned to resemble the provided Master.png
    private let backgroundGradient = LinearGradient(
        colors: [Color(red: 8/255, green: 10/255, blue: 26/255), Color(red: 18/255, green: 20/255, blue: 36/255)],
        startPoint: .top,
        endPoint: .bottom
    )
    private let cardBackground = Color(red: 28/255, green: 33/255, blue: 51/255).opacity(0.62)
    private let accentGreen = Color(red: 0/255, green: 235/255, blue: 150/255)

    // Computed filtered devices based on search text
    private var filteredKeys: [String] {
        let keys = Array(scanner.devices.keys)
        guard !searchText.trimmingCharacters(in: .whitespaces).isEmpty else { return keys.sorted() }
        let q = searchText.lowercased()
        return keys.filter { key in
            guard let d = scanner.devices[key] else { return false }
            if d.hostname.lowercased().contains(q) { return true }
            if d.ips.contains(where: { $0.contains(q) }) { return true }
            if d.mac?.lowercased().contains(q) == true { return true }
            if d.services.joined(separator: " ").lowercased().contains(q) { return true }
            return false
        }.sorted()
    }

    var body: some View {
        ZStack(alignment: .top) {
            backgroundGradient.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 18) {
                header

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        if scanner.devices.isEmpty {
                            Text("No devices discovered yet. (Give it a few seconds)")
                                .foregroundStyle(.secondary)
                                .padding(.top, 40)
                        }

                        ForEach(filteredKeys, id: \.self) { key in
                            if let device = scanner.devices[key] {
                                DeviceCardView(device: device, accentGreen: accentGreen, cardBackground: cardBackground)
                                    .padding(.horizontal)
                                    .onTapGesture {
                                        selectedDeviceKey = key
                                    }
                            }
                        }

                        // Spacer so content doesn't hide behind bottom stats
                        Color.clear.frame(height: 140)
                    }
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, 6)

            // Floating dark circle (bottom-right) and bottom stats stacked
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .bottomTrailing) {
                    bottomStats
                    // Floating dark accent circle positioned relative to the bottom bar
                    Circle()
                        .fill(LinearGradient(colors: [Color.black.opacity(0.85), Color.black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 92, height: 92)
                        .shadow(color: Color.black.opacity(0.6), radius: 20, x: 6, y: 6)
                        .offset(x: -24, y: -18)
                }
            }
        }
        // Present detail sheet when a card is tapped (use isPresented to avoid Identifiable requirement)
        .sheet(isPresented: Binding(get: { selectedDeviceKey != nil }, set: { if !$0 { selectedDeviceKey = nil } })) {
            Group {
                if let key = selectedDeviceKey, let device = scanner.devices[key] {
                    DeviceDetailView(deviceKey: key, device: device)
                } else {
                    Text("Device not found")
                }
            }
        }
        // Present search sheet
        .sheet(isPresented: $isSearchPresented) {
            NavigationStack {
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.gray)
                        TextField("Search devices, IPs, MAC, services...", text: $searchText)
#if canImport(UIKit)
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
#else
                            .disableAutocorrection(true)
#endif
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.03))
                    .cornerRadius(12)
                    .padding()

                    List {
                        ForEach(filteredKeys, id: \.self) { key in
                            if let device = scanner.devices[key] {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(device.hostname).font(.headline)
                                        if let ip = device.ips.sorted().first {
                                            Text(ip).font(.caption).foregroundColor(.gray)
                                        }
                                    }
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    isSearchPresented = false
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        selectedDeviceKey = key
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle("Search")
                .toolbar {
#if os(iOS) || os(tvOS) || os(watchOS)
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Done") { isSearchPresented = false }
                    }
#else
                    ToolbarItem(placement: .automatic) {
                        Button("Done") { isSearchPresented = false }
                    }
#endif
                }
            }
        }
        .onAppear { scanner.startBrowsing() }
    }

    // MARK: - Header
    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Network Scanner")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.white)

                HStack(spacing: 18) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .stroke(accentGreen, lineWidth: 2)
                                .frame(width: 26, height: 26)
                            Image(systemName: "globe")
                                .foregroundColor(accentGreen)
                        }
                        Text("HomeNetwork_5G")
                            .foregroundColor(Color.gray)
                            .font(.subheadline)
                    }

                    HStack(spacing: 10) {
                        Image(systemName: "waveform.path.ecg")
                            .foregroundColor(accentGreen)
                        Text("192.168.1.1")
                            .foregroundColor(Color.gray)
                            .font(.subheadline)
                    }
                }
            }

            Spacer()

            Button(action: { isSearchPresented = true }) {
                Image(systemName: "magnifyingglass")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .foregroundColor(.white)
                    .padding(18)
                    .background(accentGreen)
                    .clipShape(Circle())
                    .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 8)
            }
            .padding(.top, 6)
        }
        .padding(.horizontal)
        .padding(.top, 22)
    }

    // MARK: - Bottom stats bar
    private var bottomStats: some View {
        VStack(spacing: 0) {
            // thin divider above stats
            Rectangle()
                .fill(Color.white.opacity(0.03))
                .frame(height: 1)
                .padding(.horizontal, 6)
                .padding(.bottom, 8)

            HStack(spacing: 0) {
                StatView(number: scanner.devices.count, title: "Devices", accentGreen: accentGreen)
                    .frame(maxWidth: .infinity)
                Divider().background(Color.white.opacity(0.03)).frame(height: 60)
                StatView(number: scanner.devices.values.filter { !$0.ips.isEmpty }.count, title: "Online", accentGreen: accentGreen)
                    .frame(maxWidth: .infinity)
                Divider().background(Color.white.opacity(0.03)).frame(height: 60)
                StatView(number: scanner.devices.values.reduce(0) { $0 + $1.services.count }, title: "Services", accentGreen: accentGreen)
                    .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 18)
            .background(
                LinearGradient(colors: [Color.black.opacity(0.12), Color.black.opacity(0.28)], startPoint: .top, endPoint: .bottom)
            )
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

// MARK: - Device Card
fileprivate struct DeviceCardView: View {
    var device: BonjourScanner.Device
    let accentGreen: Color
    let cardBackground: Color

    private func serviceLabelText(_ raw: String) -> String {
        if raw.contains("_http") { return "HTTP" }
        if raw.contains("_https") { return "HTTPS" }
        if raw.contains("_ssh") { return "SSH" }
        if raw.contains("_dns") { return "DNS" }
        if raw.contains("_dhcp") { return "DHCP" }
        if raw.contains("_smb") { return "SMB" }
        return raw.components(separatedBy: ".").first ?? raw
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(LinearGradient(colors: [Color(red: 6/255, green: 42/255, blue: 40/255), Color(red: 10/255, green: 28/255, blue: 32/255)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 70, height: 70)
                    .shadow(color: Color.black.opacity(0.45), radius: 8, x: 0, y: 6)
                Image(systemName: iconName(for: device))
                    .foregroundColor(accentGreen)
                    .font(.system(size: 30, weight: .semibold))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(device.hostname)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundColor(.white)

                // Device type line (if available)
                if let type = device.deviceType, !type.isEmpty {
                    Text(type)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                }

                if let ip = device.ips.sorted().first {
                    Text(ip)
                        .foregroundColor(accentGreen)
                        .font(.system(size: 15, weight: .medium))
                }

                // MAC + Vendor line
                HStack(spacing: 6) {
                    Text(device.mac ?? "Unknown MAC")
                    if let vendor = device.vendor, !vendor.isEmpty {
                        Text("•")
                        Text(vendor)
                    }
                }
                .font(.system(size: 11))
                .foregroundColor(Color.gray.opacity(0.8))
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityLabel("MAC \(device.mac ?? "unknown"), Vendor \(device.vendor ?? "unknown")")

                // Service chips (prefixed / limited)
                HStack(spacing: 8) {
                    let svc = Array(device.services)
                    ForEach(Array(svc.prefix(4)), id: \.self) { s in
                        Text(serviceLabelText(s))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(chipColor(for: s))
                            .clipShape(Capsule())
                            .help(s) // full service string as tooltip (macOS)
                    }
                    if svc.count > 4 {
                        Text("+\(svc.count - 4)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.06))
                            .clipShape(Capsule())
                    }
                }
                .padding(.top, 6)
            }

            Spacer()

            Circle()
                .fill(accentGreen)
                .frame(width: 14, height: 14)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24).fill(cardBackground))
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color.white.opacity(0.035), lineWidth: 1))
    }

    private func iconName(for device: BonjourScanner.Device) -> String {
        let name = device.hostname.lowercased()
        if name.contains("tv") || name.contains("apple tv") { return "tv" }
        if name.contains("printer") { return "printer" }
        if name.contains("phone") || name.contains("iphone") { return "iphone" }
        if name.contains("laptop") || name.contains("macbook") { return "laptopcomputer" }
        if name.contains("playstation") || name.contains("ps5") { return "gamecontroller" }
        return "wifi"
    }

    private func chipColor(for service: String) -> Color {
        if service.contains("_http") { return Color(red: 44/255, green: 97/255, blue: 170/255) }
        if service.contains("_https") { return Color(red: 44/255, green: 97/255, blue: 170/255).opacity(0.95) }
        if service.contains("_ssh") { return Color(red: 190/255, green: 80/255, blue: 80/255) }
        if service.contains("_dns") { return Color(red: 120/255, green: 80/255, blue: 160/255) }
        if service.contains("_dhcp") { return Color.gray.opacity(0.28) }
        if service.contains("_smb") { return Color(red: 40/255, green: 120/255, blue: 80/255) }
        return Color.white.opacity(0.04)
    }
}

// MARK: - Device Detail
fileprivate struct DeviceDetailView: View {
    let deviceKey: String
    let device: BonjourScanner.Device

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.black.opacity(0.15))
                            .frame(width: 72, height: 72)
                            .overlay(Image(systemName: "wifi").foregroundColor(Color.green))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(device.hostname).font(.title2).bold().foregroundColor(.primary)
                            if let type = device.deviceType { Text(type).font(.subheadline).foregroundColor(.primary.opacity(0.85)) }
                            if let ip = device.ips.sorted().first { Text(ip).foregroundColor(Color.green).font(.callout) }
                        }
                        Spacer()
                    }

                    InfoRow(label: "MAC", value: device.mac ?? "Unknown")
                    InfoRow(label: "Vendor", value: device.vendor ?? "Unknown")
                    InfoRow(label: "Device Type", value: device.deviceType ?? "Unknown")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Services").font(.headline)
                        if device.services.isEmpty {
                            Text("None discovered").foregroundColor(.secondary).font(.caption)
                        } else {
                            ForEach(Array(device.services).sorted(), id: \.self) { s in
                                Text(s)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("IP Addresses").font(.headline)
                        ForEach(device.ips.sorted(), id: \.self) { ip in
                            Text(ip).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("Device")
            .toolbar {
#if os(iOS) || os(tvOS) || os(watchOS)
                ToolbarItem(placement: .navigationBarTrailing) { Button("Close") { dismissSheet() } }
#else
                ToolbarItem(placement: .automatic) { Button("Close") { dismissSheet() } }
#endif
            }
        }
    }

    private func dismissSheet() {
        // Dismiss using an environment key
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

// Supplementary info row view
fileprivate struct InfoRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label + ":")
                .font(.caption.bold())
                .foregroundColor(.secondary)
            Text(value)
                .font(.caption)
                .foregroundColor(.primary.opacity(0.85))
            Spacer()
        }
        .textSelection(.enabled)
    }
}

// MARK: - Bottom Stats
fileprivate struct StatView: View {
    let number: Int
    let title: String
    let accentGreen: Color

    var body: some View {
        VStack(spacing: 6) {
            Text("\(number)")
                .font(.system(size: 34, weight: .bold))
                .foregroundColor(accentGreen)
            Text(title)
                .font(.subheadline)
                .foregroundColor(Color.gray)
        }
        .padding(.vertical, 6)
    }
}

#Preview {
    ContentView()
}
