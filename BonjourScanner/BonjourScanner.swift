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
            // FIX: Apple's wildcard returns service.name as the full service type (e.g. "_ssh._tcp.")
            // We should browse directly on that value, not append the wildcard's type again.
            let serviceType = service.name.hasSuffix(".") ? service.name : service.name + "."
            if serviceBrowsers[serviceType] != nil { return } // already browsing
            log("Discovered service type via wildcard: \(serviceType) -> starting browser")
            let newBrowser = NetServiceBrowser()
            newBrowser.delegate = self
            newBrowser.searchForServices(ofType: serviceType, inDomain: "local.")
            serviceBrowsers[serviceType] = newBrowser
        } else {
            service.delegate = self
            // Reduced timeout so first devices surface faster; 5s is usually ample on LAN
            service.resolve(withTimeout: 5.0)
            let serviceType = service.type // already a full type like _ssh._tcp.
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
                if services.isEmpty {
                    discoveredServices.removeValue(forKey: serviceType)
                } else {
                    discoveredServices[serviceType] = services
                }
            }
        }
    }
    
    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        // Suppress search errors for cleaner output
    }

    // MARK: - NetServiceDelegate

    func netServiceDidResolveAddress(_ service: NetService) {
        let trimmedType = service.type.replacingOccurrences(of: ".local.", with: "")

        // Get hostname
        let hostName = service.hostName ?? "Unknown"

        // Get IP addresses, preferring IPv4
        var ipv4Addresses: [String] = []
        var ipv6Addresses: [String] = []
        guard let addresses = service.addresses, !addresses.isEmpty else {
            return
        }
        for address in addresses {
            address.withUnsafeBytes { buffer in
                guard let baseAddress = buffer.baseAddress else { return }
                let socketAddress = baseAddress.assumingMemoryBound(to: sockaddr.self)
                var presentation = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let error = getnameinfo(
                    socketAddress,
                    socklen_t(address.count),
                    &presentation,
                    socklen_t(presentation.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                guard error == 0, let ip = String(cString: presentation, encoding: .utf8) else { return }
                if ip.contains(":") {
                    ipv6Addresses.append(ip)
                } else {
                    ipv4Addresses.append(ip)
                }
            }
        }
        let ipAddresses = ipv4Addresses + ipv6Addresses

        // Use hostname as key, or first IP if hostname not available
        let key = hostName != "Unknown" ? hostName : (ipAddresses.first ?? "Unknown")

        // Create ServiceInfo with port and type information
        let serviceInfo = ServiceInfo(name: service.name, port: service.port, type: trimmedType)

        // Update devices dict
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.devices[key] == nil {
                self.devices[key] = Device(hostname: hostName, ips: Set(ipAddresses), services: [], mac: nil, vendor: nil, deviceType: nil)
            }
            self.devices[key]!.ips.formUnion(ipAddresses)
            self.devices[key]!.services.insert(serviceInfo)
            self.devices[key]!.deviceType = self.inferDeviceType(from: hostName, services: self.devices[key]!.services)
            self.objectWillChange.send()
        }

        // Ping the first IPv4 IP to update ARP table and get MAC
        guard let firstIP = ipv4Addresses.first ?? ipv6Addresses.first, !pingedHosts.contains(firstIP) else { return }
        pingedHosts.insert(firstIP)
        DispatchQueue.global().async { [weak self] in
            self?.pingAndGetMAC(for: firstIP, hostname: key)
        }
        log("Resolved service: name=\(service.name) type=\(service.type) host=\(hostName) port=\(service.port) ips=\(ipAddresses.joined(separator: ","))")
    }

    func netService(_ service: NetService, didNotResolve errorDict: [String: NSNumber]) {
        // Optionally print failed resolution
        // print("Failed to resolve service: \(service.name)")
    }

    private func pingAndGetMAC(for ip: String, hostname: String) {
        // Skip IPv6 for MAC retrieval
        guard !ip.contains(":") else { return }

        // First, check if MAC is already in ARP
        if let mac = getMACFromARP(for: ip) {
            DispatchQueue.main.async { [weak self] in
                guard let self = self, var device = self.devices[hostname] else { return }
                device.mac = mac
                device.vendor = self.getVendor(from: mac)
                device.deviceType = self.inferDeviceType(from: device.hostname, services: device.services)
                self.devices[hostname] = device
                self.objectWillChange.send()
            }
            return
        }

        #if os(macOS)
        // Instead of calling external 'ping' (which can spam 'Operation not permitted'),
        // send a tiny UDP packet to provoke ARP resolution silently.
        triggerARPResolution(ip: ip)

        // Re-check ARP after short delay
        DispatchQueue.global().asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self = self else { return }
            if let mac = self.getMACFromARP(for: ip) {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self, var device = self.devices[hostname] else { return }
                    device.mac = mac
                    device.vendor = self.getVendor(from: mac)
                    device.deviceType = self.inferDeviceType(from: device.hostname, services: device.services)
                    self.devices[hostname] = device
                    self.objectWillChange.send()
                }
            } else {
                // One more attempt a little later
                DispatchQueue.global().asyncAfter(deadline: .now() + 3.0) { [weak self] in
                    guard let self = self else { return }
                    if let mac = self.getMACFromARP(for: ip) {
                        DispatchQueue.main.async { [weak self] in
                            guard let self = self, var device = self.devices[hostname] else { return }
                            device.mac = mac
                            device.vendor = self.getVendor(from: mac)
                            device.deviceType = self.inferDeviceType(from: device.hostname, services: device.services)
                            self.devices[hostname] = device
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
            device.deviceType = self.inferDeviceType(from: device.hostname, services: device.services)
            self.devices[hostname] = device
            self.objectWillChange.send()
        }
        #endif
    }

    #if os(macOS)
    private func triggerARPResolution(ip: String) {
        // Send a single empty UDP datagram to port 9 (discard) to trigger ARP without needing ICMP privileges.
        ip.withCString { cStr in
            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = in_port_t(9).bigEndian // discard port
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
        let arpProcess = Process()
        arpProcess.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        arpProcess.arguments = ["-n", ip]
        let pipe = Pipe()
        arpProcess.standardOutput = pipe
        do {
            try arpProcess.run()
            arpProcess.waitUntilExit()
        } catch {
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8) else { return nil }
        return parseMAC(from: output)
        #else
        return nil
        #endif
    }

    private func parseMAC(from output: String) -> String? {
        // Parse output like: "192.168.1.1 (192.168.1.1) at xx:xx:xx:xx:xx:xx on en0 ifscope [ethernet]"
        guard !output.contains("incomplete") else { return nil }
        guard let range = output.range(of: "at [0-9a-f:]{17}", options: .regularExpression) else { return nil }
        return String(output[range]).replacingOccurrences(of: "at ", with: "")
    }

    private func getVendor(from mac: String) -> String? {
        let oui = mac.prefix(8).replacingOccurrences(of: ":", with: "").lowercased()
        return ouiDict[oui]
    }

    // UPDATED: vendor-aware and richer heuristics
    private func inferDeviceType(from hostname: String, services: Set<ServiceInfo>) -> String? {
        let lowerHostname = hostname.lowercased()
        let vendorLower = devices[hostname]?.vendor?.lowercased() ?? ""
        let serviceTypes = Set(services.map { $0.type.lowercased() })
        let instanceNames = services.map { $0.name.lowercased() }
        func hasType(_ fragment: String) -> Bool { serviceTypes.contains { $0.contains(fragment) } }
        func anyInstance(_ fragment: String) -> Bool { instanceNames.contains { $0.contains(fragment) } }

        // Quick helpers for composite logic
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

        // Strong hostname identifiers (specific Macs, iOS etc.)
        switch true {
        case lowerHostname.contains("macbook air") || (lowerHostname.contains("macbook") && lowerHostname.contains("air")): return "MacBook Air"
        case lowerHostname.contains("macbook pro"): return "MacBook Pro"
        case lowerHostname.contains("macbook"): return "MacBook"
        case lowerHostname.contains("mac-mini") || lowerHostname.contains("mac mini") || lowerHostname.contains("mini"): return "Mac Mini"
        case lowerHostname.contains("imac"): return "iMac"
        case lowerHostname.contains("iphone"): return "iPhone"
        case lowerHostname.contains("ipad"): return "iPad"
        case lowerHostname.contains("apple-tv") || lowerHostname.contains("appletv"): return "Apple TV"
        case lowerHostname.contains("homepod"): return "HomePod"
        case lowerHostname.contains("applewatch") || lowerHostname.contains("apple-watch") || lowerHostname.contains("watch"): return "Apple Watch"
        case lowerHostname.contains("raspberrypi") || lowerHostname.contains("raspberry-pi"): return "Raspberry Pi"
        case lowerHostname.contains("esp32") || lowerHostname.contains("esp8266"): return "ESP Device"
        case lowerHostname.contains("zhimi-airpurifier"): return "Zhimi Air Purifier"
        default: break
        }

        // Determine Apple Mac via service signature (even if hostname lacks 'mac')
        let isAppleVendor = vendorLower.contains("apple")
        let macServiceSignature = (hasFileOrRemote || (hasSleepProxy && hasCompanion)) && isAppleVendor
        if macServiceSignature {
            if lowerHostname.contains("mini") { return "Mac Mini" }
            if lowerHostname.contains("imac") { return "iMac" }
            return "Mac"
        }

        // Apple TV heuristics: media remote tv services OR AirPlay w/o file/remote & w/o HomeKit (most Apple TVs lack HAP) OR explicit tv services
        let appleTVCandidate = hasMediaRemoteTV || (hasAirPlay && !hasRAOP && !hasFileOrRemote) || (hasAirPlay && hasRAOP && hasMediaRemoteTV)

        // HomePod heuristics: AirPlay + RAOP + (HomeKit OR name hint) and NOT file/remote services and NOT Apple TV specific services
        let homePodCandidate = hasAirPlay && hasRAOP && (hasHAP || homePodNameHint) && !hasFileOrRemote && !hasMediaRemoteTV

        if homePodCandidate { return "HomePod" }
        if appleTVCandidate { return "Apple TV" }

        // Xiaomi / Mi IO
        if hasType("_miio._udp") {
            if lowerHostname.contains("airpurifier") || anyInstance("airpurifier") { return "Zhimi Air Purifier" }
            return "Xiaomi Mi Device"
        }

        // Home / smart home
        if hasHAP { return "HomeKit Accessory" }
        if hasType("_matter._tcp") { return "Matter Device" }

        // Media / streaming
        if hasType("_googlecast._tcp") { return "Chromecast" }
        if hasType("_spotify-connect._tcp") { return "Spotify Connect Device" }
        if hasType("_sonos._tcp") { return "Sonos Speaker" }

        // Gaming
        if lowerHostname.contains("playstation") || lowerHostname.contains("ps5") { return "PlayStation" }
        if lowerHostname.contains("xbox") { return "Xbox" }
        if lowerHostname.contains("nintendo") { return "Nintendo Switch" }

        // Printers / scanners
        if (hasType("_ipp._tcp") || hasType("_ipps._tcp")) && hasType("_printer._tcp") { return "Network Printer" }
        if hasType("_ipp._tcp") || hasType("_ipps._tcp") { return "Network Printer" }
        if hasType("_printer._tcp") { return "Printer" }
        if hasType("_scanner._tcp") { return "Network Scanner" }

        // File / network infra
        if hasSMB || hasAFP { return "File Server" }
        if hasType("_ftp._tcp") { return "FTP Server" }
        if hasSSH { return "SSH Server" }
        if hasType("_telnet._tcp") { return "Telnet Server" }
        if hasType("_http._tcp") { return "Web Server" }

        // Raspberry Pi vendor heuristic
        if vendorLower.contains("raspberry") { return "Raspberry Pi" }

        // Apple fallback with ASQUIC signature
        if hasType("_asquic._udp") {
            if hasRAOP && hasAirPlay && !hasFileOrRemote { return "HomePod" }
            if hasAirPlay && !hasRAOP { return "Apple TV" }
            if hasCompanion { return lowerHostname.contains("ipad") ? "iPad" : "iPhone" }
        }
        return nil
    }

    // Map ports / Bonjour types / instance names to human friendly labels
    func getServiceDisplayName(port: Int, type: String, name: String) -> String {
        // Option C logic: Known name only for standard port; name + :port for non-standard.
        // First, classify by Bonjour service type (most reliable). Then fallback to port map. Unknown => ":port".
        let lowerType = type.lowercased()
        // Helper closure
        func standardized(_ base: String, standardPort: Int?) -> String {
            if let sp = standardPort, sp == port { return base } else if let _ = standardPort { return "\(base) :\(port)" } else { return "\(base) :\(port)" }
        }
        // Service-type driven identification with standard port assumptions
        switch true {
        case lowerType.contains("_ssh._tcp"): return standardized("SSH", standardPort: 22)
        case lowerType.contains("_https._tcp"): return standardized("HTTPS", standardPort: 443)
        case lowerType.contains("_http._tcp"): return standardized("HTTP", standardPort: 80)
        case lowerType.contains("_ftp._tcp"): return standardized("FTP", standardPort: 21)
        case lowerType.contains("_smb._tcp"): return standardized("SMB", standardPort: 445)
        case lowerType.contains("_afp._tcp") || lowerType.contains("_afpovertcp._tcp"): return standardized("AFP", standardPort: 548)
        case lowerType.contains("_printer._tcp"): return "Printer" // Typically virtual; multiple ports; leave generic
        case lowerType.contains("_ipp._tcp") || lowerType.contains("_ipps._tcp"): return standardized("IPP", standardPort: 631)
        case lowerType.contains("_scanner._tcp"): return "Scanner"
        case lowerType.contains("_airplay._tcp"): return standardized("AirPlay", standardPort: 7000) // classic port 7000; AirPlay2 may vary
        case lowerType.contains("_raop._tcp"): return standardized("AirPlay Audio", standardPort: 7000)
        case lowerType.contains("_homekit._tcp") || lowerType.contains("_hap._tcp"): return "HomeKit" // HAP uses dynamic ports
        case lowerType.contains("_miio._udp"): return "Mi IO"
        case lowerType.contains("_googlecast._tcp"): return "Chromecast"
        case lowerType.contains("_spotify-connect._tcp"): return "Spotify"
        case lowerType.contains("_companion-link._tcp"): return "Companion Link"
        case lowerType.contains("_asquic._udp"): return "ASQUIC"
        case lowerType.contains("_telnet._tcp"): return standardized("Telnet", standardPort: 23)
        case lowerType.contains("_dns._udp"): return standardized("DNS", standardPort: 53)
        case lowerType.contains("_dhcp._udp"): return "DHCP" // differentiate client/server not critical here
        case name.lowercased().contains("homepodsensor"): return "HomePod Sensor"
        default: break
        }
        // Port-based fallback (only if not matched above)
        let portToName: [Int: (String, Int?)] = [
            20: ("FTP Data", 20),
            21: ("FTP", 21),
            22: ("SSH", 22),
            23: ("Telnet", 23),
            25: ("SMTP", 25),
            53: ("DNS", 53),
            67: ("DHCP Server", 67),
            68: ("DHCP Client", 68),
            80: ("HTTP", 80),
            110: ("POP3", 110),
            143: ("IMAP", 143),
            443: ("HTTPS", 443),
            993: ("IMAPS", 993),
            995: ("POP3S", 995),
            631: ("IPP", 631),
            5000: ("UPnP", 5000),
            5353: ("mDNS", 5353),
            8080: ("HTTP", 80), // treat as non-standard HTTP
            8443: ("HTTPS", 443) // treat as non-standard HTTPS
        ]
        if let (base, std) = portToName[port] {
            if std == port { return base } else { return "\(base) :\(port)" }
        }
        // Unknown: just show port
        return ":\(port)"
    }

    // Helper to describe NetService error codes
    private func netServiceErrorDescription(_ errorCode: Int) -> String {
        switch errorCode {
        case -72000: return "NetServiceUnknownError"
        case -72001: return "NetServiceCollisionError"
        case -72002: return "NetServiceNotFoundError"
        case -72003: return "NetServiceActivityInProgress"
        case -72004: return "NetServiceInvalidError"
        case -72005: return "NetServiceBadArgumentError"
        case -72006: return "NetServiceCancelledError"
        case -72007: return "NetServiceTimeoutError"
        default: return "Unknown NetService error"
        }
    }
}
