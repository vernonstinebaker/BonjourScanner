import BonjourCore
import SwiftUI

struct DeviceCardView: View {
    let device: Device
    let maxVisible: Int
    var isSelected: Bool = false

    @State private var isHovered = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(device.isOnline ? AppTheme.accentSoft : Color.secondary.opacity(0.10))
                    .frame(width: 44, height: 44)
                Image(systemName: iconName)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(device.isOnline ? AppTheme.accent : .secondary)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(cleanHostname)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 4)
                    Circle()
                        .fill(device.isOnline ? AppTheme.accent : AppTheme.offlineDot)
                        .frame(width: 8, height: 8)
                        .accessibilityLabel(device.isOnline ? "Online" : "Offline")
                }

                HStack(spacing: 6) {
                    if let ip = device.bestDisplayIP {
                        Text(ip)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(device.isOnline ? AppTheme.accent : .secondary)
                            .lineLimit(1)
                    }
                    if device.ips.count > 1 {
                        Text("+\(device.ips.count - 1)")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .foregroundStyle(.secondary)
                            .background(Capsule().fill(Color.primary.opacity(0.07)))
                    }
                    if let type = device.deviceType, !type.isEmpty {
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(type)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                if let vendor = device.vendor, !vendor.isEmpty {
                    Text(vendor)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                servicePills
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .instrumentCard(cornerRadius: 12, isSelected: isSelected)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(AppTheme.accent.opacity(isHovered && !isSelected ? 0.25 : 0), lineWidth: 1)
        )
        .onHover { isHovered = $0 }
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
        .accessibilityHint("Opens device details")
    }

    private var accessibilitySummary: String {
        var parts = [cleanHostname, device.isOnline ? "Online" : "Offline"]
        if let type = device.deviceType { parts.append(type) }
        if let ip = device.bestDisplayIP { parts.append(ip) }
        if let vendor = device.vendor, !vendor.isEmpty { parts.append(vendor) }
        if !device.services.isEmpty {
            parts.append("\(device.services.count) services")
        }
        return parts.joined(separator: ", ")
    }

    private var iconName: String {
        let type = device.deviceType?.lowercased() ?? ""
        switch true {
        case type.contains("homepod"): return "homepod"
        case type.contains("iphone"): return "iphone"
        case type.contains("ipad"): return "ipad"
        case type.contains("macbook"): return "laptopcomputer"
        case type.contains("imac"), type.contains("mac pro"): return "desktopcomputer"
        case type.contains("mac mini"): return "macmini"
        case type.contains("mac"): return "desktopcomputer"
        case type.contains("apple tv"): return "appletv"
        case type.contains("router"), type.contains("gateway"): return "wifi.router"
        case type.contains("printer"): return "printer"
        case type.contains("file server"), type.contains("nas"): return "externaldrive"
        case type.contains("raspberry pi"): return "cpu"
        case type.contains("homekit"): return "house"
        case type.contains("tv"), type.contains("television"): return "tv"
        case type.contains("speaker"), type.contains("audio"): return "speaker.wave.2"
        case type.contains("camera"): return "camera"
        case type.contains("phone"): return "iphone"
        case type.contains("computer"), type.contains("pc"): return "desktopcomputer"
        case type.contains("laptop"): return "laptopcomputer"
        default: return "wifi"
        }
    }

    private var servicePills: some View {
        let compiled = ServiceLabelCompiler.shared.compile(for: device.services, maxVisible: maxVisible)
        return Group {
            if !compiled.pillLabels.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(compiled.pillLabels, id: \.self) { label in
                            let baseLabel = label.hasPrefix("+")
                                ? label
                                : (label.components(separatedBy: " ×").first ?? label)
                            Text(label)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(label.hasPrefix("+") ? Color.secondary : .white)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    label.hasPrefix("+")
                                        ? Color.primary.opacity(0.08)
                                        : serviceChipColor(for: baseLabel)
                                )
                                .clipShape(Capsule())
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    private var cleanHostname: String {
        var hostname = device.hostname
        if hostname.hasSuffix(".local.") {
            hostname.removeLast(7)
        } else if hostname.hasSuffix(".local") {
            hostname.removeLast(6)
        }
        return hostname
    }
}
