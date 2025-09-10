import Foundation
import Combine

/// A class for scanning Bonjour devices, retrieving their details including MAC addresses, vendors, and inferred device types.
class BonjourScanner: NSObject, NetServiceBrowserDelegate, NetServiceDelegate, ObservableObject {
    private let wildcardBrowser = NetServiceBrowser()
    private var serviceBrowsers: [String: NetServiceBrowser] = [:]
    private var discoveredServices: [String: [NetService]] = [:]
    @Published var devices: [String: Device] = [:]
    @Published var debugLog: [String] = []
    private var pingedHosts: Set<String> = []
    private var ouiDict: [String: String] = [:]
    private var updateTimer: Timer?
    private var fallbackStarted = false
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    struct Device {
        var hostname: String
        var ips: Set<String>
        var services: Set<ServiceInfo>
        var mac: String?
        var vendor: String?
        var deviceType: String?
        var modelHint: String?
        var deviceTypeConfidence: DeviceTypeConfidence = .unknown
        var classificationReason: String? = nil
    }

    enum DeviceTypeConfidence: Int, Comparable, CustomStringConvertible {
        case unknown = 0, low = 1, medium = 2, high = 3
        static func < (lhs: DeviceTypeConfidence, rhs: DeviceTypeConfidence) -> Bool { lhs.rawValue < rhs.rawValue }
        var description: String { switch self { case .unknown: return "Unknown"; case .low: return "Low"; case .medium: return "Medium"; case .high: return "High" } }
    }

    struct Classification {
        let type: String?
        let confidence: DeviceTypeConfidence
        let reason: String
    }

    struct ServiceInfo: Hashable {
        let name: String
        let port: Int
        let type: String
        
        // Use a computed property that delegates to the parent scanner's instance method
        func displayName(in scanner: BonjourScanner) -> String {
            return scanner.getServiceDisplayName(port: port, type: type, name: name)
        }
        
        // Default display name for use when scanner reference isn't available
        var displayName: String {
            // Default formatting when scanner isn't available
            if let lastDot = type.lastIndex(of: ".") {
                let serviceName = String(type[..<lastDot])
                if serviceName.hasPrefix("_") && (serviceName.hasSuffix("._tcp") || serviceName.hasSuffix("._udp")) {
                    return String(serviceName.dropFirst())
                }
                return serviceName
            }
            return ":\(port)"
        }
    }

    override init() {
        super.init()
        wildcardBrowser.delegate = self
        loadOUIDatabase()
    }

    func startBrowsing() {
        log("Starting wildcard browse _services._dns-sd._udp")
        wildcardBrowser.searchForServices(ofType: "_services._dns-sd._udp", inDomain: "local.")
        // START IMMEDIATELY: also browse a curated set of common service types so devices appear quickly
        // Previously we waited 6 seconds before calling startFallbackBrowsers(), causing an initial blank UI.
        if !fallbackStarted { startFallbackBrowsers() }
        // Retain a much shorter safety timer only to catch rare networks where nothing resolves quickly.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self = self else { return }
            if self.devices.isEmpty { self.startFallbackBrowsers() }
        }
    }

    private func loadOUIDatabase() {
        guard let fileURL = Bundle.main.url(forResource: "oui", withExtension: "csv") else {
            print("OUI database not found in bundle")
            return
        }
        do {
            let content = try String(contentsOf: fileURL, encoding: .utf8)
            let lines = content.split(separator: "\n", omittingEmptySubsequences: true)
            for line in lines {
                let parts = line.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: true)
                guard parts.count == 2 else { continue }
                let oui = parts[0].replacingOccurrences(of: "-", with: "").lowercased()
                let vendor = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                ouiDict[oui] = vendor
            }
        } catch {
            print("Failed to load OUI database: \(error.localizedDescription)")
        }
    }
    
    private func startFallbackBrowsers() {
        guard !fallbackStarted else { return }
        fallbackStarted = true
        let types = ["_http._tcp.", "_https._tcp.", "_ssh._tcp.", "_smb._tcp.", "_afpovertcp._tcp.", "_airplay._tcp.", "_raop._tcp.", "_hap._tcp.", "_homekit._tcp.", "_miio._udp.", "_ipp._tcp.", "_printer._tcp.", "_googlecast._tcp.", "_spotify-connect._tcp."]
        log("Fallback browse starting for: \(types.joined(separator: ", "))")
        for t in types {
            if serviceBrowsers[t] != nil { continue }
            let b = NetServiceBrowser(); b.delegate = self; b.searchForServices(ofType: t, inDomain: "local.")
            serviceBrowsers[t] = b
        }
    }

    private func log(_ message: String) {
        let stamp = Date().timeIntervalSince1970
        let line = String(format: "[%0.3f] %@", stamp, message)
        print(line)
        debugLog.append(line)
        if debugLog.count > 400 { debugLog.removeFirst(debugLog.count - 400) }
    }

    // MARK: - NetServiceBrowserDelegate

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        if browser == wildcardBrowser {
            let serviceType = service.name.hasSuffix(".") ? service.name : service.name + "."
            if serviceBrowsers[serviceType] != nil { return }
            log("Discovered service type via wildcard: \(serviceType) -> starting browser")
            let newBrowser = NetServiceBrowser(); newBrowser.delegate = self
            newBrowser.searchForServices(ofType: serviceType, inDomain: "local.")
            serviceBrowsers[serviceType] = newBrowser
        } else {
            service.delegate = self
            service.resolve(withTimeout: 5.0)
            let serviceType = service.type
            log("Found instance: name=\(service.name) type=\(serviceType) resolving...")
            if discoveredServices[serviceType] == nil { discoveredServices[serviceType] = [] }
            discoveredServices[serviceType]?.append(service)
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        if browser != wildcardBrowser {
            let trimmedType = service.type.replacingOccurrences(of: ".local.", with: "")
            let serviceType = "\(service.name).\(trimmedType)"
            if var services = discoveredServices[serviceType] {
                services.removeAll { $0 == service }
                if services.isEmpty { discoveredServices.removeValue(forKey: serviceType) } else { discoveredServices[serviceType] = services }
            }
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) { }

    // MARK: - NetServiceDelegate

    func netServiceDidResolveAddress(_ service: NetService) {
        let trimmedType = service.type.replacingOccurrences(of: ".local.", with: "")
        let hostName = service.hostName ?? "Unknown"
        var ipv4: [String] = []; var ipv6: [String] = []
        guard let addresses = service.addresses, !addresses.isEmpty else { return }
        for address in addresses {
            address.withUnsafeBytes { buffer in
                guard let base = buffer.baseAddress else { return }
                let sa = base.assumingMemoryBound(to: sockaddr.self)
                var pres = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let err = getnameinfo(sa, socklen_t(address.count), &pres, socklen_t(pres.count), nil, 0, NI_NUMERICHOST)
                guard err == 0, let ip = String(cString: pres, encoding: .utf8) else { return }
                if ip.contains(":") { ipv6.append(ip) } else { ipv4.append(ip) }
            }
        }
        let allIPs = ipv4 + ipv6
        let key = hostName != "Unknown" ? hostName : (allIPs.first ?? "Unknown")
        let serviceInfo = ServiceInfo(name: service.name, port: service.port, type: trimmedType)
        var extractedModel: String? = nil
        if let txtData = service.txtRecordData() {
            let dict = NetService.dictionary(fromTXTRecord: txtData)
            if let md = dict["model"], let s = String(data: md, encoding: .utf8), !s.isEmpty { extractedModel = s }
            else if let dm = dict["deviceModel"], let s2 = String(data: dm, encoding: .utf8), !s2.isEmpty { extractedModel = s2 }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.devices[key] == nil {
                self.devices[key] = Device(hostname: hostName, ips: Set(allIPs), services: [], mac: nil, vendor: nil, deviceType: nil, modelHint: extractedModel, deviceTypeConfidence: .unknown, classificationReason: nil)
            }
            if let m = extractedModel, self.devices[key]!.modelHint == nil { self.devices[key]!.modelHint = m }
            self.devices[key]!.ips.formUnion(allIPs)
            self.devices[key]!.services.insert(serviceInfo)
            self.applyClassification(for: key)
            self.objectWillChange.send()
        }
        if let firstIP = ipv4.first ?? ipv6.first, !pingedHosts.contains(firstIP) {
            pingedHosts.insert(firstIP)
            DispatchQueue.global().async { [weak self] in self?.pingAndGetMAC(for: firstIP, hostname: key) }
        }
        log("Resolved service: name=\(service.name) type=\(service.type) host=\(hostName) port=\(service.port) ips=\(allIPs.joined(separator: ","))")
    }

    func netService(_ service: NetService, didNotResolve errorDict: [String : NSNumber]) { }

    private func pingAndGetMAC(for ip: String, hostname: String) {
        guard !ip.contains(":") else { return }
        if let mac = getMACFromARP(for: ip) {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, var device = self.devices[hostname] else { return }
                device.mac = mac
                device.vendor = self.getVendor(from: mac)
                self.devices[hostname] = device
                self.applyClassification(for: hostname)
                self.objectWillChange.send()
            }
            return
        }
#if os(macOS)
        triggerARPResolution(ip: ip)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self = self else { return }
            if let mac = self.getMACFromARP(for: ip) {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, var device = self.devices[hostname] else { return }
                    device.mac = mac
                    device.vendor = self.getVendor(from: mac)
                    self.devices[hostname] = device
                    self.applyClassification(for: hostname)
                    self.objectWillChange.send()
                }
            } else {
                DispatchQueue.global().asyncAfter(deadline: .now() + 3.0) { [weak self] in
                    guard let self = self else { return }
                    if let mac = self.getMACFromARP(for: ip) {
                        DispatchQueue.main.async { [weak self] in
                            guard let self = self, var device = self.devices[hostname] else { return }
                            device.mac = mac
                            device.vendor = self.getVendor(from: mac)
                            self.devices[hostname] = device
                            self.applyClassification(for: hostname)
                            self.objectWillChange.send()
                        }
                    }
                }
            }
        }
#else
        DispatchQueue.main.async { [weak self] in
            guard let self = self, var device = self.devices[hostname] else { return }
            device.mac = "Not available on iOS"
            self.devices[hostname] = device
            self.applyClassification(for: hostname)
            self.objectWillChange.send()
        }
#endif
    }

#if os(macOS)
    private func triggerARPResolution(ip: String) {
        ip.withCString { cStr in
            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = in_port_t(9).bigEndian
            inet_aton(cStr, &addr.sin_addr)
            let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            if sock >= 0 {
                var one: UInt8 = 0
                withUnsafePointer(to: &addr) { ptr in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                        _ = withUnsafePointer(to: &one) { bytePtr in
                            sendto(sock, bytePtr, 1, 0, saPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
                close(sock)
            }
        }
    }
#endif

    private func getMACFromARP(for ip: String) -> String? {
#if os(macOS)
        let proc = Process(); proc.executableURL = URL(fileURLWithPath: "/usr/sbin/arp"); proc.arguments = ["-n", ip]
        let pipe = Pipe(); proc.standardOutput = pipe
        do { try proc.run(); proc.waitUntilExit() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let out = String(data: data, encoding: .utf8) else { return nil }
        return parseMAC(from: out)
#else
        return nil
#endif
    }

    private func parseMAC(from output: String) -> String? {
        guard !output.contains("incomplete") else { return nil }
        guard let range = output.range(of: "at [0-9a-f:]{17}", options: .regularExpression) else { return nil }
        return String(output[range]).replacingOccurrences(of: "at ", with: "")
    }

    private func getVendor(from mac: String) -> String? {
        let oui = mac.prefix(8).replacingOccurrences(of: ":", with: "").lowercased()
        return ouiDict[oui]
    }

    // Classification utilities (from previous implementation)
    func classifyDevice(hostname: String, services: Set<ServiceInfo>) -> Classification {
        let lowerHostname = hostname.lowercased()
        let vendorLower = devices[hostname]?.vendor?.lowercased() ?? ""
        let modelHint = devices[hostname]?.modelHint?.lowercased() ?? ""
        let serviceTypes = Set(services.map { $0.type.lowercased() })
        let instanceNames = services.map { $0.name.lowercased() }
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
        case lowerHostname.contains("mac-mini") || lowerHostname.contains("mac mini") || lowerHostname.contains("mini"): return Classification(type: "Mac Mini", confidence: .medium, reason: "Hostname contains mini")
        case lowerHostname.contains("imac"): return Classification(type: "iMac", confidence: .high, reason: "Hostname contains imac")
        case lowerHostname.contains("iphone"): return Classification(type: "iPhone", confidence: .high, reason: "Hostname contains iphone")
        case lowerHostname.contains("ipad"): return Classification(type: "iPad", confidence: .high, reason: "Hostname contains ipad")
        case lowerHostname.contains("apple-tv") || lowerHostname.contains("appletv"): return Classification(type: "Apple TV", confidence: .medium, reason: "Hostname contains appletv")
        case lowerHostname.contains("homepod"): return Classification(type: "HomePod", confidence: .medium, reason: "Hostname contains homepod")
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
        if hasType("_miio._udp") { return Classification(type: (lowerHostname.contains("airpurifier") || anyInstance("airpurifier")) ? "Zhimi Air Purifier" : "Xiaomi Mi Device", confidence: .medium, reason: "MiIO service") }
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

    private func applyClassification(for key: String) {
        guard var device = devices[key] else { return }
        let classification = classifyDevice(hostname: device.hostname, services: device.services)
        if let newType = classification.type {
            if device.deviceType == nil || classification.confidence >= device.deviceTypeConfidence || (device.deviceType == newType && classification.confidence > device.deviceTypeConfidence) {
                device.deviceType = newType
                device.deviceTypeConfidence = classification.confidence
                device.classificationReason = classification.reason
            }
        }
        devices[key] = device
    }

    private func inferDeviceType(from hostname: String, services: Set<ServiceInfo>) -> String? { classifyDevice(hostname: hostname, services: services).type }

    // Map ports / Bonjour types / instance names to human friendly labels (Option C: append :port only if non-standard)
    func getServiceDisplayName(port: Int, type: String, name: String) -> String {
        let lowerType = type.lowercased()
        func standardized(_ base: String, standardPort: Int?) -> String { if let sp = standardPort, sp == port { return base } else if let _ = standardPort { return "\(base) :\(port)" } else { return "\(base) :\(port)" } }
        switch true {
        case lowerType.contains("_ssh._tcp"): return standardized("SSH", standardPort: 22)
        case lowerType.contains("_https._tcp"): return standardized("HTTPS", standardPort: 443)
        case lowerType.contains("_http._tcp"): return standardized("HTTP", standardPort: 80)
        case lowerType.contains("_ftp._tcp"): return standardized("FTP", standardPort: 21)
        case lowerType.contains("_smb._tcp"): return standardized("SMB", standardPort: 445)
        case lowerType.contains("_afp._tcp") || lowerType.contains("_afpovertcp._tcp"): return standardized("AFP", standardPort: 548)
        case lowerType.contains("_printer._tcp"): return "Printer"
        case lowerType.contains("_ipp._tcp") || lowerType.contains("_ipps._tcp"): return standardized("IPP", standardPort: 631)
        case lowerType.contains("_scanner._tcp"): return "Scanner"
        case lowerType.contains("_airplay._tcp"): return standardized("AirPlay", standardPort: 7000)
        case lowerType.contains("_raop._tcp"): return standardized("AirPlay Audio", standardPort: 7000)
        case lowerType.contains("_homekit._tcp") || lowerType.contains("_hap._tcp"): return "HomeKit"
        case lowerType.contains("_miio._udp"): return "Mi IO"
        case lowerType.contains("_googlecast._tcp"): return "Chromecast"
        case lowerType.contains("_spotify-connect._tcp"): return "Spotify"
        case lowerType.contains("_sonos._tcp"): return "Sonos"
        case lowerType.contains("_companion-link._tcp"): return "Companion Link"
        case lowerType.contains("_asquic._udp"): return "ASQUIC"
        case lowerType.contains("_telnet._tcp"): return standardized("Telnet", standardPort: 23)
        case lowerType.contains("_dns._udp"): return standardized("DNS", standardPort: 53)
        case lowerType.contains("_dhcp._udp"): return "DHCP"
        case name.lowercased().contains("homepodsensor"): return "HomePod Sensor"
        default: break }
        let portToName: [Int: (String, Int?)] = [20:("FTP Data",20),21:("FTP",21),22:("SSH",22),23:("Telnet",23),25:("SMTP",25),53:("DNS",53),67:("DHCP Server",67),68:("DHCP Client",68),80:("HTTP",80),110:("POP3",110),143:("IMAP",143),443:("HTTPS",443),993:("IMAPS",993),995:("POP3S",995),631:("IPP",631),5000:("UPnP",5000),5353:("mDNS",5353),8080:("HTTP",80),8443:("HTTPS",443)]
        if let (base,std) = portToName[port] { return std == port ? base : "\(base) :\(port)" }
        return ":\(port)"
    }
}
