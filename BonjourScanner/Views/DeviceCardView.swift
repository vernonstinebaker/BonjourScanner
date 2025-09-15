import SwiftUI

struct DeviceCardView: View {
    let device: Device
    let accentGreen: Color
    let cardBackground: Color

    let maxVisible: Int

    init(device: Device, accentGreen: Color, cardBackground: Color, maxVisible: Int) {
        self.device = device
        self.accentGreen = accentGreen
        self.cardBackground = cardBackground
        self.maxVisible = maxVisible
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
        let compiler = ServiceLabelCompiler()
        let result = compiler.compile(for: device.services, maxVisible: maxVisible)
        return Group {
            if !result.pillLabels.isEmpty {
                HStack(spacing: 4) {
                    ForEach(result.pillLabels, id: \.self) { label in
                        let baseLabel = label.hasPrefix("+") ? label : (label.components(separatedBy: " ×").first ?? label)
                        Text(label)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(label.hasPrefix("+") ? Color.white.opacity(0.06) : serviceChipColor(for: baseLabel))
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
}
