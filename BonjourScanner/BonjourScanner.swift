import Foundation
import Combine

/// A class for scanning Bonjour devices, retrieving their details including MAC addresses, vendors, and inferred device types.
class BonjourScanner: NSObject, NetServiceBrowserDelegate, NetServiceDelegate, ObservableObject {
    private let wildcardBrowser = NetServiceBrowser()
    private var serviceBrowsers: [String: NetServiceBrowser] = [:]
    private var discoveredServices: [String: [NetService]] = [:]
    @Published var devices: [String: Device] = [:]
    private var pingedHosts: Set<String> = []
    private var ouiDict: [String: String] = [:]
    private var updateTimer: Timer?
    private let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    struct Device {
        var hostname: String
        var ips: Set<String>
        var services: Set<String>
        var mac: String?
        var vendor: String?
        var deviceType: String?
    }

    override init() {
        super.init()
        wildcardBrowser.delegate = self
        loadOUIDatabase()
    }

    func startBrowsing() {
        print("Browsing for Bonjour devices and their services...")
        wildcardBrowser.searchForServices(ofType: "_services._dns-sd._udp", inDomain: "local.")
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
    
    // MARK: - NetServiceBrowserDelegate

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        if browser == wildcardBrowser {
            // Wildcard browser found a service type
            let trimmedType = service.type.replacingOccurrences(of: ".local.", with: "")

            // Create a new browser for this specific service type to find instances
            let fullServiceType = "\(service.name).\(trimmedType)"
            let newBrowser = NetServiceBrowser()
            newBrowser.delegate = self
            newBrowser.searchForServices(ofType: fullServiceType, inDomain: "local.")
            serviceBrowsers[fullServiceType] = newBrowser
        } else {
            // Specific service browser found a service instance
            service.delegate = self
            service.resolve(withTimeout: 15.0)
            let trimmedType = service.type.replacingOccurrences(of: ".local.", with: "")
            let serviceType = "\(service.name).\(trimmedType)"
            if discoveredServices[serviceType] == nil {
                discoveredServices[serviceType] = []
            }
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
        let serviceType = "\(service.name).\(trimmedType)"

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

        // Update devices dict
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.devices[key] == nil {
                self.devices[key] = Device(hostname: hostName, ips: Set(ipAddresses), services: [], mac: nil, vendor: nil, deviceType: self.inferDeviceType(from: hostName, services: []))
            }
            self.devices[key]!.ips.formUnion(ipAddresses)
            self.devices[key]!.services.insert(serviceType)
            self.devices[key]!.deviceType = self.inferDeviceType(from: hostName, services: self.devices[key]!.services)
            self.objectWillChange.send()
        }

        // Ping the first IPv4 IP to update ARP table and get MAC
        guard let firstIP = ipv4Addresses.first ?? ipv6Addresses.first, !pingedHosts.contains(firstIP) else { return }
        pingedHosts.insert(firstIP)
        DispatchQueue.global().async { [weak self] in
            self?.pingAndGetMAC(for: firstIP, hostname: key)
        }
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

    private func inferDeviceType(from hostname: String, services: Set<String>) -> String? {
        let lowerHostname = hostname.lowercased()
        let serviceList = services.joined(separator: " ").lowercased()

        switch true {
        case lowerHostname.contains("iphone"): return "iPhone"
        case lowerHostname.contains("ipad"): return "iPad"
        case lowerHostname.contains("macbook"): return "MacBook"
        case lowerHostname.contains("mac mini"): return "Mac Mini"
        case lowerHostname.contains("imac"): return "iMac"
        case lowerHostname.contains("apple tv"): return "Apple TV"
        case lowerHostname.contains("xiaomi") || serviceList.contains("xiaomi"): return "Xiaomi Device"
        case lowerHostname.contains("zhimi"): return "Zhimi Air Purifier"
        case serviceList.contains("_airplay._tcp"): return "Apple Device (AirPlay)"
        case serviceList.contains("_smb._tcp"): return "SMB Server"
        case serviceList.contains("_ssh._tcp"): return "SSH Server"
        case serviceList.contains("_http._tcp"): return "Web Server"
        default: return nil
        }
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
