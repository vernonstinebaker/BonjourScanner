import Foundation

struct DeviceClassifier {
    struct Classification {
        let type: String?
        let confidence: DeviceTypeConfidence
        let reason: String
    }
    enum DeviceTypeConfidence: Int, Comparable, CustomStringConvertible {
        case unknown = 0, low = 1, medium = 2, high = 3
        static func < (lhs: DeviceTypeConfidence, rhs: DeviceTypeConfidence) -> Bool { lhs.rawValue < rhs.rawValue }
        var description: String { switch self { case .unknown: return "Unknown"; case .low: return "Low"; case .medium: return "Medium"; case .high: return "High" } }
    }
    struct Context {
        let hostname: String
        let vendor: String?
        let modelHint: String?
        let services: Set<ServiceInfo>
    }
    static func classify(_ ctx: Context) -> Classification {
        let hostname = ctx.hostname
        let lowerHostname = hostname.lowercased()
        let vendorLower = (ctx.vendor ?? "").lowercased()
        let modelHint = (ctx.modelHint ?? "").lowercased()
        let serviceTypes = Set(ctx.services.map { $0.type.lowercased() })
        let instanceNames = ctx.services.map { $0.name.lowercased() }
        func hasType(_ fragment: String) -> Bool { serviceTypes.contains { $0.contains(fragment) } }
        func anyInstance(_ fragment: String) -> Bool { instanceNames.contains { $0.contains(fragment) } }
        let hasAirPlay = hasType("_airplay._tcp")
        let hasRAOP = hasType("_raop._tcp")
        let hasHAP = hasType("_hap._tcp") || hasType("_homekit._tcp")
        let hasSSH = hasType("_ssh._tcp")
        let hasSMB = hasType("_smb._tcp")
        let hasAFP = hasType("_afp._tcp") || hasType("_afpovertcp._tcp")
        let hasVNC = hasType("_rfb._tcp")
        let hasFileOrRemote = hasSSH || hasSMB || hasAFP || hasVNC
        let hasSleepProxy = hasType("_sleep-proxy._udp")
        let hasMediaRemoteTV = hasType("_mediaremotetv._tcp") || hasType("_appletv") || hasType("_appletv-v2._tcp") || hasType("_touch-able._tcp")
        let hasCompanion = hasType("_companion-link._tcp")
        let homePodNameHint = anyInstance("homepod") || anyInstance("homepodsensor")
        let isAppleVendor = vendorLower.contains("apple")
        if !modelHint.isEmpty {
            if modelHint.contains("appletv") { return Classification(type: "Apple TV", confidence: .high, reason: "Model hint \(modelHint)") }
            if modelHint.contains("audioaccessory") || modelHint.contains("homepod") { return Classification(type: "HomePod", confidence: .high, reason: "Model hint \(modelHint)") }
            if modelHint.contains("mac") { return Classification(type: lowerHostname.contains("mini") ? "Mac Mini" : (lowerHostname.contains("book") ? "MacBook" : "Mac"), confidence: .high, reason: "Model hint \(modelHint)") }
            if modelHint.contains("iphone") { return Classification(type: "iPhone", confidence: .high, reason: "Model hint \(modelHint)") }
            if modelHint.contains("ipad") { return Classification(type: "iPad", confidence: .high, reason: "Model hint \(modelHint)") }
        }
        switch true {
        case lowerHostname.contains("macbook air") || (lowerHostname.contains("macbook") && lowerHostname.contains("air")): return Classification(type: "MacBook Air", confidence: .high, reason: "Hostname contains macbook air")
        case lowerHostname.contains("macbook pro"): return Classification(type: "MacBook Pro", confidence: .high, reason: "Hostname contains macbook pro")
        case lowerHostname.contains("macbook"): return Classification(type: "MacBook", confidence: .high, reason: "Hostname contains macbook")
        case lowerHostname.contains("imac"): return Classification(type: "iMac", confidence: .high, reason: "Hostname contains imac")
        case lowerHostname.contains("iphone"): return Classification(type: "iPhone", confidence: .high, reason: "Hostname contains iphone")
        case lowerHostname.contains("ipad"): return Classification(type: "iPad", confidence: .high, reason: "Hostname contains ipad")
        case lowerHostname.contains("apple-tv") || lowerHostname.contains("appletv"): return Classification(type: "Apple TV", confidence: .medium, reason: "Hostname contains appletv")
        case lowerHostname.contains("homepod"): return Classification(type: "HomePod", confidence: .medium, reason: "Hostname contains homepod")
        case lowerHostname.contains("mac-mini") || lowerHostname.contains("mac mini"): return Classification(type: "Mac Mini", confidence: .high, reason: "Hostname contains mac mini")
        case lowerHostname.contains("mini"): return Classification(type: "Mac Mini", confidence: .medium, reason: "Hostname contains mini")
        case lowerHostname.contains("raspberrypi") || lowerHostname.contains("raspberry-pi"): return Classification(type: "Raspberry Pi", confidence: .medium, reason: "Hostname matches raspberry pattern")
        default: break
        }
        if isAppleVendor && (hasFileOrRemote || (hasSleepProxy && hasCompanion)) {
            let base = lowerHostname.contains("mini") ? "Mac Mini" : (lowerHostname.contains("imac") ? "iMac" : (lowerHostname.contains("macbook") ? (lowerHostname.contains("air") ? "MacBook Air" : (lowerHostname.contains("pro") ? "MacBook Pro" : "MacBook")) : "Mac"))
            let svcList = [hasSSH ? "SSH" : nil, hasSMB ? "SMB" : nil, hasAFP ? "AFP" : nil, hasVNC ? "VNC" : nil].compactMap { $0 }.joined(separator: ",")
            return Classification(type: base, confidence: .high, reason: "Apple vendor + file/remote services (\(svcList))")
        }
        let homePodCandidate = hasAirPlay && hasRAOP && (hasHAP || homePodNameHint) && !hasFileOrRemote && !hasMediaRemoteTV
        let appleTVCandidate = hasMediaRemoteTV || (hasAirPlay && !hasRAOP && !hasFileOrRemote) || (hasAirPlay && hasRAOP && hasMediaRemoteTV)
        if homePodCandidate { return Classification(type: "HomePod", confidence: .high, reason: "AirPlay + RAOP + HomeKit/name and no file/remote") }
        if appleTVCandidate { return Classification(type: "Apple TV", confidence: .high, reason: "Media Remote / AirPlay signature") }
        if hasType("_miio._udp") {
            return Classification(type: (lowerHostname.contains("airpurifier") || anyInstance("airpurifier")) ? "Zhimi Air Purifier" : "Xiaomi Mi Device", confidence: .medium, reason: "MiIO service")
        }
        if hasHAP { return Classification(type: "HomeKit Accessory", confidence: .low, reason: "HomeKit only") }
        if hasType("_matter._tcp") { return Classification(type: "Matter Device", confidence: .low, reason: "Matter service") }
        if hasType("_sonos._tcp") { return Classification(type: "Sonos Speaker", confidence: .medium, reason: "Sonos service") }
        if hasType("_spotify-connect._tcp") { return Classification(type: "Spotify Connect Device", confidence: .low, reason: "Spotify Connect only") }
        if hasType("_googlecast._tcp") { return Classification(type: "Chromecast", confidence: .medium, reason: "Google Cast service") }
        if (hasType("_ipp._tcp") || hasType("_ipps._tcp")) && hasType("_printer._tcp") { return Classification(type: "Network Printer", confidence: .medium, reason: "IPP + Printer") }
        if hasType("_ipp._tcp") || hasType("_ipps._tcp") { return Classification(type: "Network Printer", confidence: .low, reason: "IPP only") }
        if hasType("_printer._tcp") { return Classification(type: "Printer", confidence: .low, reason: "Printer only") }
        if hasType("_scanner._tcp") { return Classification(type: "Network Scanner", confidence: .low, reason: "Scanner service") }
        if hasSMB || hasAFP { return Classification(type: "File Server", confidence: .low, reason: "File sharing services") }
        if hasSSH { return Classification(type: "SSH Server", confidence: .low, reason: "SSH only") }
        if hasType("_ftp._tcp") { return Classification(type: "FTP Server", confidence: .low, reason: "FTP only") }
        if hasType("_telnet._tcp") { return Classification(type: "Telnet Server", confidence: .low, reason: "Telnet only") }
        if hasType("_http._tcp") { return Classification(type: "Web Server", confidence: .low, reason: "HTTP only") }
        if vendorLower.contains("raspberry") { return Classification(type: "Raspberry Pi", confidence: .medium, reason: "Raspberry vendor OUI") }
        if hasType("_asquic._udp") {
            if hasRAOP && hasAirPlay && !hasFileOrRemote { return Classification(type: "HomePod", confidence: .medium, reason: "ASQUIC + AirPlay + RAOP") }
            if hasAirPlay && !hasRAOP { return Classification(type: "Apple TV", confidence: .medium, reason: "ASQUIC + AirPlay") }
            if hasCompanion { return Classification(type: lowerHostname.contains("ipad") ? "iPad" : "iPhone", confidence: .low, reason: "ASQUIC + Companion Link") }
        }
        return Classification(type: nil, confidence: .unknown, reason: "Insufficient signals")
    }
}
