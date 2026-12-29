import BonjourCore
import Foundation
import Observation

@MainActor
@Observable
final class DeviceDetailViewModel {
    @ObservationIgnored private let deviceStore: DeviceStore
    @ObservationIgnored private let deviceKey: String
    private let initialDevice: Device

    init(deviceStore: DeviceStore, deviceKey: String, initialDevice: Device) {
        self.deviceStore = deviceStore
        self.deviceKey = deviceKey
        self.initialDevice = initialDevice
    }

    /// Reads live state from the observable `DeviceStore`, falling back to the initial snapshot.
    var device: Device {
        deviceStore.devices[deviceKey] ?? initialDevice
    }

    // MARK: - Basic Info

    var cleanHostname: String {
        var hostname = device.hostname
        if hostname.hasSuffix(".local.") {
            hostname.removeLast(7)
        } else if hostname.hasSuffix(".local") {
            hostname.removeLast(6)
        }
        return hostname
    }

    var isOnline: Bool {
        device.isOnline
    }

    var primaryIPAddress: String? {
        device.bestDisplayIP
    }

    var allIPAddresses: [String] {
        device.ips.sorted()
    }

    // MARK: - Icon Logic

    var iconName: String {
        let type = device.deviceType?.lowercased() ?? ""
        let svcTypes = device.services.map(\.type).joined(separator: " ").lowercased()
        let hostname = device.hostname.lowercased()

        if let typeIcon = deviceTypeIcon(for: type) { return typeIcon }
        if let serviceIcon = serviceIcon(for: svcTypes) { return serviceIcon }
        return hostnameIcon(for: hostname)
    }

    private func deviceTypeIcon(for type: String) -> String? {
        let map: [(String, String)] = [
            ("homepod", "homepod"), ("iphone", "iphone"), ("ipad", "ipad"),
            ("macbook", "laptopcomputer"), ("imac", "desktopcomputer"), ("mac pro", "desktopcomputer"),
            ("mac mini", "macmini"), ("mac", "desktopcomputer"), ("apple tv", "appletv"),
            ("apple watch", "applewatch"), ("printer", "printer"), ("scanner", "scanner"),
            ("raspberry pi", "cpu"), ("file server", "externaldrive"), ("homekit", "house")
        ]
        return map.first { type.contains($0.0) }?.1
    }

    private func serviceIcon(for svcTypes: String) -> String? {
        switch true {
        case svcTypes.contains("_smb._tcp"): "externaldrive"
        case svcTypes.contains("_ssh._tcp"): "terminal"
        case svcTypes.contains("_http._tcp") || svcTypes.contains("_https._tcp"): "globe"
        case svcTypes.contains("_airplay._tcp"): "airplayvideo"
        case svcTypes.contains("_homekit._tcp") || svcTypes.contains("_hap._tcp"): "house"
        case svcTypes.contains("_googlecast._tcp"): "tv"
        case svcTypes.contains("_spotify-connect._tcp"): "music.note"
        case svcTypes.contains("_sonos._tcp"): "speaker.wave.2"
        default: nil
        }
    }

    private func hostnameIcon(for hostname: String) -> String {
        switch true {
        case hostname.contains("router"): "wifi.router"
        case hostname.contains("nas"): "externaldrive"
        case hostname.contains("server"): "server.rack"
        case hostname.contains("camera"): "camera"
        case hostname.contains("tv"): "tv"
        case hostname.contains("phone"): "iphone"
        default: "wifi"
        }
    }

    // MARK: - Service Organization

    var groupedServices: [ServiceGroup] {
        let grouped = Dictionary(grouping: device.services) { $0.displayName }
        return grouped.map { displayName, services in
            ServiceGroup(
                displayName: displayName,
                services: services.sorted { $0.port < $1.port },
                count: services.count
            )
        }.sorted { $0.displayName < $1.displayName }
    }

    var servicesByCategory: [ServiceCategory: [ServiceInfo]] {
        var categories: [ServiceCategory: [ServiceInfo]] = [:]
        for service in device.services {
            let category = categorizeService(service)
            categories[category, default: []].append(service)
        }
        for (category, services) in categories {
            categories[category] = services.sorted { $0.port < $1.port }
        }
        return categories
    }

    // MARK: - Service Statistics

    var serviceStats: ServiceStats {
        let totalServices = device.services.count
        let uniqueServiceTypes = Set(device.services.map(\.type)).count
        let ports = device.services.map(\.port)
        let portRange: (min: Int, max: Int)? = if let minPort = ports.min(), let maxPort = ports.max() {
            (min: minPort, max: maxPort)
        } else {
            nil
        }

        return ServiceStats(
            totalCount: totalServices,
            uniqueTypes: uniqueServiceTypes,
            portRange: portRange
        )
    }

    // MARK: - Device Classification Info

    var classificationInfo: ClassificationInfo {
        ClassificationInfo(
            deviceType: device.deviceType,
            confidence: device.deviceTypeConfidence,
            reasoning: device.classificationReason
        )
    }

    // MARK: - Helper Methods

    private func categorizeService(_ service: ServiceInfo) -> ServiceCategory {
        let type = service.type.lowercased()

        switch true {
        case type.contains("_ssh._tcp"): return .remoteAccess
        case type.contains("_smb._tcp") || type.contains("_afp._tcp") || type
            .contains("_adisk._tcp"): return .fileSharing
        case type.contains("_http._tcp") || type.contains("_https._tcp"): return .web
        case type.contains("_printer._tcp") || type.contains("_ipp._tcp"): return .printing
        case type.contains("_airplay._tcp") || type.contains("_raop._tcp"): return .media
        case type.contains("_homekit._tcp") || type.contains("_hap._tcp"): return .homeAutomation
        case type.contains("_googlecast._tcp") || type.contains("_spotify-connect._tcp") || type
            .contains("_sonos._tcp"):
            return .multimedia
        case type.contains("_scanner._tcp"): return .imaging
        case type.contains("_ftp._tcp") || type.contains("_telnet._tcp"): return .legacy
        default: return .other
        }
    }
}

// MARK: - Supporting Types

struct ServiceGroup {
    let displayName: String
    let services: [ServiceInfo]
    let count: Int
}

struct ServiceStats {
    let totalCount: Int
    let uniqueTypes: Int
    let portRange: (min: Int, max: Int)?
}

struct ClassificationInfo {
    let deviceType: String?
    let confidence: DeviceTypeConfidence
    let reasoning: String?
}

enum ServiceCategory: String, CaseIterable {
    case remoteAccess = "Remote Access"
    case fileSharing = "File Sharing"
    case web = "Web Services"
    case printing = "Printing"
    case media = "Media"
    case homeAutomation = "Home Automation"
    case multimedia = "Multimedia"
    case imaging = "Imaging"
    case legacy = "Legacy"
    case other = "Other"
}
