import Foundation

class DeviceDetailViewModel: ObservableObject {
    let device: BonjourScanner.Device

    init(device: BonjourScanner.Device) {
        self.device = device
    }

    var cleanHostname: String {
        var h = device.hostname
        if h.hasSuffix(".local.") { h.removeLast(7) } else if h.hasSuffix(".local") { h.removeLast(6) }
        return h
    }

    var iconName: String {
        let type = device.deviceType?.lowercased() ?? ""
        let svcTypes = device.services.map { $0.type }.joined(separator: " ").lowercased()
        switch true {
        case type.contains("homepod"): return "homepod"
        case type.contains("iphone"): return "iphone"
        case type.contains("ipad"): return "ipad"
        case type.contains("macbook"): return "laptopcomputer"
        case type.contains("imac"): return "desktopcomputer"
        case type.contains("mac mini"): return "macmini"
        case type.contains("apple tv"): return "appletv"
        case type.contains("printer"): return "printer"
        case type.contains("scanner"): return "scanner"
        case svcTypes.contains("_smb._tcp"): return "externaldrive"
        case svcTypes.contains("_ssh._tcp"): return "terminal"
        case svcTypes.contains("_http._tcp"): return "globe"
        default: return "wifi"
        }
    }

    var groupedServices: [String: [ServiceInfo]] {
        Dictionary(grouping: device.services) { $0.displayName }
    }
}