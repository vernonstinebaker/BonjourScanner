import BonjourCore
import Combine
import Foundation

class DeviceDetailViewModel: ObservableObject {
    private let deviceStore: DeviceStore
    private let deviceKey: String
    @Published var device: Device

    init(deviceStore: DeviceStore, deviceKey: String, initialDevice: Device) {
        self.deviceStore = deviceStore
        self.deviceKey = deviceKey
        self.device = initialDevice

        // Observe device changes
        deviceStore.objectWillChange.sink { [weak self] _ in
            Task { [weak self] in
                guard let self = self else { return }
                if let updatedDevice = self.deviceStore.getDevice(key: self.deviceKey) {
                    await MainActor.run {
                        self.device = updatedDevice
                    }
                }
            }
        }.store(in: &cancellables)
    }

    private var cancellables = Set<AnyCancellable>()

    // MARK: - Basic Info
    var cleanHostname: String {
        var h = device.hostname
        if h.hasSuffix(".local.") { h.removeLast(7) } else if h.hasSuffix(".local") { h.removeLast(6) }
        return h
    }

    var isOnline: Bool {
        !device.ips.isEmpty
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
        let svcTypes = device.services.map { $0.type }.joined(separator: " ").lowercased()
        let hostname = device.hostname.lowercased()

        switch true {
        // Device type based icons
        case type.contains("homepod"): return "homepod"
        case type.contains("iphone"): return "iphone"
        case type.contains("ipad"): return "ipad"
        case type.contains("macbook air"): return "laptopcomputer"
        case type.contains("macbook pro"): return "laptopcomputer"
        case type.contains("macbook"): return "laptopcomputer"
        case type.contains("imac"): return "desktopcomputer"
        case type.contains("mac mini"): return "macmini"
        case type.contains("mac pro"): return "desktopcomputer"
        case type.contains("apple tv"): return "appletv"
        case type.contains("apple watch"): return "applewatch"

        // Service-based icons
        case type.contains("printer"): return "printer"
        case type.contains("scanner"): return "scanner"
        case svcTypes.contains("_smb._tcp"): return "externaldrive"
        case svcTypes.contains("_ssh._tcp"): return "terminal"
        case svcTypes.contains("_http._tcp") || svcTypes.contains("_https._tcp"): return "globe"
        case svcTypes.contains("_airplay._tcp"): return "airplayvideo"
        case svcTypes.contains("_homekit._tcp"): return "house"
        case svcTypes.contains("_googlecast._tcp"): return "tv"
        case svcTypes.contains("_spotify-connect._tcp"): return "music.note"
        case svcTypes.contains("_sonos._tcp"): return "speaker.wave.2"

        // Hostname-based fallbacks
        case hostname.contains("router"): return "wifi.router"
        case hostname.contains("nas"): return "externaldrive"
        case hostname.contains("server"): return "server.rack"
        case hostname.contains("camera"): return "camera"
        case hostname.contains("tv"): return "tv"
        case hostname.contains("phone"): return "iphone"

        default: return "wifi"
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

        // Sort services within each category
        for (category, services) in categories {
            categories[category] = services.sorted { $0.port < $1.port }
        }

        return categories
    }

    // MARK: - Service Statistics
    var serviceStats: ServiceStats {
        let totalServices = device.services.count
        let uniqueServiceTypes = Set(device.services.map { $0.type }).count
        let portRange = device.services.isEmpty ? nil : (min: device.services.map { $0.port }.min()!, max: device.services.map { $0.port }.max()!)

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
        case type.contains("_smb._tcp") || type.contains("_afp._tcp"): return .fileSharing
        case type.contains("_http._tcp") || type.contains("_https._tcp"): return .web
        case type.contains("_printer._tcp") || type.contains("_ipp._tcp"): return .printing
        case type.contains("_airplay._tcp") || type.contains("_raop._tcp"): return .media
        case type.contains("_homekit._tcp") || type.contains("_hap._tcp"): return .homeAutomation
        case type.contains("_googlecast._tcp") || type.contains("_spotify-connect._tcp") || type.contains("_sonos._tcp"): return .multimedia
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