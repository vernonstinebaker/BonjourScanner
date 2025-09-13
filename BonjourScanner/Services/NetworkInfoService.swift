import Foundation
import Combine
import Network
#if canImport(CoreWLAN)
import CoreWLAN
#endif
#if canImport(SystemConfiguration)
import SystemConfiguration
#endif
#if canImport(NetworkExtension)
import NetworkExtension
#endif
#if canImport(SystemConfiguration.CaptiveNetwork)
import SystemConfiguration.CaptiveNetwork
#endif
#if canImport(CoreLocation)
import CoreLocation
#endif
import Darwin

/// Provides current network SSID (when available) and a primary local IPv4 address.
/// macOS: Uses CoreWLAN and airport command for Wi‑Fi SSID.
/// iOS: SSID generally unavailable without special entitlements.
/// Falls back gracefully and updates periodically and on path changes.
#if false
final class NetworkInfoService: ObservableObject {
    @Published var ssid: String = "—"
    @Published var primaryIPAddress: String = "—"
    @Published var networkStatus: String = "Detecting..."
    @Published var hasVPN: Bool = false

    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "NetworkInfoService.queue")
    private var ticker: AnyCancellable?

    // Performance optimization: cache results to reduce redundant operations
    private var lastUpdateTime: Date = Date.distantPast
    private var cachedSSID: String?
    private var cachedPrimaryIP: String?
    private var cachedNetworkStatus: String?
    private var cachedHasVPN: Bool?
    private let cacheValidityDuration: TimeInterval = 30 // 30 seconds

    init(refreshInterval: TimeInterval = 15) {
        // COMMENTED OUT: Continuous network monitoring disabled for performance
        // Task { @MainActor in self.update() }
        // monitor = NWPathMonitor()
        // monitor?.pathUpdateHandler = { [weak self] _ in
        //     Task { @MainActor in self?.update() }
        // }
        // monitor?.start(queue: queue)
        // ticker = Timer.publish(every: refreshInterval, on: .main, in: .common)
        //     .autoconnect()
        //     .sink { [weak self] _ in
        //         Task { @MainActor in self?.update() }
        //     }

        // Just get the IP address once for KV store functionality
        Task { @MainActor in
            await self.getPrimaryIPAddressOnce()
        }
    }

    /// Gets the primary IP address once for KV store network detection
    private func getPrimaryIPAddressOnce() async {
        // Simple IP detection without continuous monitoring
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else {
            primaryIPAddress = "—"
            return
        }
        defer { freeifaddrs(ifaddr) }

        var candidates: [(ip: String, name: String, isEnInterface: Bool, isLinkLocal: Bool)] = []

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let flags = Int32(ifa.ifa_flags)
            guard (flags & IFF_UP) == IFF_UP else { continue }
            guard (flags & IFF_LOOPBACK) != IFF_LOOPBACK else { continue }
            guard ifa.ifa_addr.pointee.sa_family == sa_family_t(AF_INET) else { continue }

            var addr = ifa.ifa_addr.pointee
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let r = getnameinfo(&addr, socklen_t(addr.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            guard r == 0, let ip = String(validating: host, as: UTF8.self) else { continue }

            let name = String(cString: ifa.ifa_name)
            let isEnInterface = name.hasPrefix("en")
            let isLinkLocal = ip.hasPrefix("169.254.") // Link-local/APIPA addresses

            candidates.append((ip: ip, name: name, isEnInterface: isEnInterface, isLinkLocal: isLinkLocal))
        }

        // Prioritize: non-link-local en interfaces > non-link-local interfaces > link-local en interfaces > link-local interfaces
        let prioritized = candidates.sorted { (a, b) -> Bool in
            if a.isLinkLocal != b.isLinkLocal {
                return !a.isLinkLocal // Prefer non-link-local
            }
            if a.isEnInterface != b.isEnInterface {
                return a.isEnInterface // Prefer en interfaces
            }
            return false // Keep original order for same priority
        }

        if let best = prioritized.first {
            primaryIPAddress = best.ip
            print("DEBUG: Primary IP detected (one-time): \(best.ip)")
        } else {
            primaryIPAddress = "—"
            print("DEBUG: No primary IP detected")
        }
    }

    // COMMENTED OUT: Continuous network monitoring disabled for performance
    private func update() {
        let now = Date()
        let timeSinceLastUpdate = now.timeIntervalSince(lastUpdateTime)

        // Performance optimization: use cached values if recent
        if timeSinceLastUpdate < cacheValidityDuration,
           let cachedSSID = cachedSSID,
           let cachedIP = cachedPrimaryIP,
           let cachedStatus = cachedNetworkStatus,
           let cachedVPN = cachedHasVPN {

            // Update published values from cache (no logging for cached updates)
            ssid = cachedSSID
            primaryIPAddress = cachedIP
            networkStatus = cachedStatus
            hasVPN = cachedVPN
            return
        }

        // Only log actual updates, not cached ones
        print("🔥 NetworkInfoService: update() called! (cache expired)")
        var statusUpdates: [String] = []

        #if os(macOS)
        statusUpdates.append("macOS")

        // Use Network framework to check WiFi connectivity first
        if let path = monitor?.currentPath, path.usesInterfaceType(.wifi) {
            // We're on WiFi, try to get SSID
            if let ssid = getWiFiSSID() {
                if self.ssid != ssid {
                    DispatchQueue.main.async { self.ssid = ssid }
                }
                statusUpdates.append("SSID: \(ssid)")
            } else {
                // Provide detailed status about WiFi state
                #if os(macOS)
                if isWiFiConnected() {
                    statusUpdates.append("WiFi connected (hidden network)")
                } else {
                    let client = CWWiFiClient.shared()
                    if let interface = client.interface() {
                        if interface.powerOn() {
                            statusUpdates.append("WiFi on but not connected")
                        } else {
                            statusUpdates.append("WiFi off")
                        }
                    } else {
                        statusUpdates.append("No WiFi interface")
                    }
                }
                #else
                statusUpdates.append("WiFi connected (SSID unavailable)")
                #endif
            }
        } else {
            statusUpdates.append("Not on WiFi")
        }
        #else
        statusUpdates.append("iOS")

        // Use Network framework to check WiFi connectivity
        if let path = monitor?.currentPath, path.usesInterfaceType(.wifi) {
            // On iOS, try to get SSID with proper entitlements
            if let ssid = getWiFiSSID() {
                if self.ssid != ssid {
                    DispatchQueue.main.async { self.ssid = ssid }
                }
                statusUpdates.append("SSID: \(ssid)")
            } else {
                statusUpdates.append("WiFi connected (SSID requires entitlements)")
            }
        } else {
            statusUpdates.append("Not on WiFi")
        }
        #endif

        let allIPs = Self.getAllIPAddresses()
        let vpnDetected = Self.detectVPN()
        if vpnDetected != hasVPN {
            DispatchQueue.main.async { self.hasVPN = vpnDetected }
        }

        if let primaryIP = Self.primaryIPv4Address() {
            if primaryIP != primaryIPAddress {
                DispatchQueue.main.async { self.primaryIPAddress = primaryIP }
            }

            if vpnDetected {
                // Show VPN IP prominently when VPN is active
                let vpnIPs = allIPs.filter { $0.2 == "VPN" }
                let localIPs = allIPs.filter { $0.2 != "VPN" }

                if let vpnIP = vpnIPs.first {
                    statusUpdates.append("VPN IP: \(vpnIP.1)")
                }
                if let localIP = localIPs.first {
                    statusUpdates.append("Local IP: \(localIP.1)")
                }
            } else {
                statusUpdates.append("IP: \(primaryIP)")
            }
        } else {
            statusUpdates.append("No IP detected")
        }

        statusUpdates.append(vpnDetected ? "VPN: Active" : "VPN: None")

        let finalStatus = statusUpdates.joined(separator: " • ")

        DispatchQueue.main.async {
            self.networkStatus = finalStatus

            // Cache the results for performance optimization
            self.cachedSSID = self.ssid
            self.cachedPrimaryIP = self.primaryIPAddress
            self.cachedNetworkStatus = finalStatus
            self.cachedHasVPN = self.hasVPN
            self.lastUpdateTime = Date()
        }
    }

    private func getWiFiSSID() -> String? {
        print("NetworkInfoService: getWiFiSSID() called!")
        print("NetworkInfoService: Platform check - os(macOS): \(true), os(iOS): \(false)")

        #if os(macOS)
        print("NetworkInfoService: ✅ Using macOS CoreWLAN path")
        // Use CoreWLAN framework with better error handling
        let client = CWWiFiClient.shared()

        // Check if we have a WiFi interface
        guard let interface = client.interface() else {
            print("NetworkInfoService: No WiFi interface found")
            return nil
        }

        // Check if WiFi is powered on
        guard interface.powerOn() else {
            print("NetworkInfoService: WiFi interface is powered off")
            return nil
        }

        // Try to get SSID
        if let ssid = interface.ssid(), !ssid.isEmpty {
            print("NetworkInfoService: Found SSID via CoreWLAN: \(ssid)")
            return ssid
        } else {
            print("NetworkInfoService: WiFi interface exists but no SSID available")

            // Add detailed debugging information
            print("NetworkInfoService: Interface details:")
            print("  - Interface name: \(interface.interfaceName ?? "unknown")")
            print("  - Hardware address: \(interface.hardwareAddress() ?? "unknown")")
            print("  - Security mode: \(interface.security().rawValue)")
            print("  - RSSI: \(interface.rssiValue())")
            print("  - Noise: \(interface.noiseMeasurement())")
            print("  - Transmit rate: \(interface.transmitRate())")
            if let wlanChannel = interface.wlanChannel() {
                print("  - Channel: \(wlanChannel.channelNumber)")
            } else {
                print("  - Channel: unknown")
            }

            // Check for hidden network indicators
            let rssi = interface.rssiValue()
            let isHiddenNetwork = (rssi == 0 || interface.security() == .unknown)

            if isHiddenNetwork {
                print("NetworkInfoService: Connected to hidden WiFi network - SSID not broadcast")
                print("NetworkInfoService: This is normal behavior for networks with 'Broadcast SSID' disabled")
            } else {
                print("NetworkInfoService: Connected to visible WiFi network")
            }

            // Try alternative methods
            if let ssid = getSSIDFromSystemConfiguration() {
                return ssid
            }

            // For hidden networks or when WiFi entitlements are not available,
            // we cannot retrieve the SSID name. This is expected behavior.
            print("NetworkInfoService: Cannot retrieve SSID - this may be due to:")
            print("  - Hidden network (SSID not broadcast)")
            print("  - Missing WiFi entitlements in provisioning profile")
            print("  - Sandbox restrictions")
            return nil
        }

        #elseif os(iOS)
        print("NetworkInfoService: Using iOS NetworkExtension path")
        // Use the provided iOS implementation with proper entitlements
        return getiOSSSID()

        #else
        // Other platforms don't have reliable WiFi SSID access
        return nil
        #endif
    }

    #if os(macOS)
    private func isWiFiConnected() -> Bool {
        let client = CWWiFiClient.shared()
        guard let interface = client.interface() else { return false }
        guard interface.powerOn() else { return false }

        // Check if we have an IP address on a WiFi interface
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return false }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let flags = Int32(ifa.ifa_flags)
            guard (flags & IFF_UP) == IFF_UP else { continue }
            guard (flags & IFF_LOOPBACK) != IFF_LOOPBACK else { continue }
            guard ifa.ifa_addr.pointee.sa_family == sa_family_t(AF_INET) else { continue }

            let name = String(cString: ifa.ifa_name)
            if name.hasPrefix("en") { // WiFi interfaces typically start with "en"
                return true
            }
        }
        return false
    }
    #endif

    #if os(iOS)
    private func getiOSSSID() -> String? {
        print("NetworkInfoService: getiOSSSID() called - this should not happen on macOS!")
        if #available(iOS 14.0, *) {
            print("NetworkInfoService: Calling NEHotspotNetwork.fetchCurrent")
            // Use NetworkExtension for iOS 14+
            // Note: Requires location permissions and proper entitlements
            let semaphore = DispatchSemaphore(value: 0)
            var result: String? = nil

            NEHotspotNetwork.fetchCurrent { network in
                print("NetworkInfoService: NEHotspotNetwork callback received")
                result = network?.ssid
                semaphore.signal()
            }

            // Wait for async completion (with timeout)
            _ = semaphore.wait(timeout: .now() + 2.0)
            return result
        } else {
            // Fallback for iOS < 14 using CaptiveNetwork
            if let interfaces = CNCopySupportedInterfaces() as? [String] {
                for interface in interfaces {
                    if let interfaceInfo = CNCopyCurrentNetworkInfo(interface as CFString) as? [String: AnyObject],
                       let ssid = interfaceInfo[kCNNetworkInfoKeySSID as String] as? String {
                        return ssid
                    }
                }
            }
            return nil
        }
    }
    #endif



    #if os(macOS)
    private func getSSIDFromSystemConfiguration() -> String? {
        #if canImport(SystemConfiguration)
        let storeRef = SCDynamicStoreCreate(nil, "BonjourScanner" as CFString, nil, nil)
        if let storeRef = storeRef {
            // Try common WiFi interface names
            let interfaces = ["en0", "en1", "en2", "en3", "en4"]

            for interface in interfaces {
                let wifiKey = "State:/Network/Interface/\(interface)/AirPort" as CFString
                if let wifiInfo = SCDynamicStoreCopyValue(storeRef, wifiKey) as? [String: Any],
                   let ssid = wifiInfo["SSID"] as? String, !ssid.isEmpty {
                    return ssid
                }
            }

            // Try to find the primary interface
            let globalKey = "State:/Network/Global/IPv4" as CFString
            if let globalInfo = SCDynamicStoreCopyValue(storeRef, globalKey) as? [String: Any],
               let primaryInterface = globalInfo["PrimaryInterface"] as? String {
                let interfaceKey = "State:/Network/Interface/\(primaryInterface)/AirPort" as CFString
                if let interfaceInfo = SCDynamicStoreCopyValue(storeRef, interfaceKey) as? [String: Any],
                   let ssid = interfaceInfo["SSID"] as? String, !ssid.isEmpty {
                    return ssid
                }
            }
        }
        #endif
        return nil
    }
    #endif

    #if os(macOS)
    private func getSSIDFromSystemProfiler() -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        process.arguments = ["SPAirPortDataType", "-xml"]

        let pipe = Pipe()
        process.standardOutput = pipe

        do {
            try process.run()
            process.waitUntilExit()

            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            if let xmlString = String(data: data, encoding: .utf8) {
                // Parse the XML to find SSID
                if let ssid = parseSSIDFromSystemProfilerXML(xmlString) {
                    print("NetworkInfoService: Found SSID via system_profiler: \(ssid)")
                    return ssid
                }
            }
        } catch {
            print("NetworkInfoService: Failed to run system_profiler: \(error)")
        }

        return nil
    }

    private func parseSSIDFromSystemProfilerXML(_ xmlString: String) -> String? {
        // Simple XML parsing to find SSID
        let lines = xmlString.components(separatedBy: "\n")
        var inWiFiSection = false

        for line in lines {
            if line.contains("<key>SPAirPortDataType</key>") {
                inWiFiSection = true
                continue
            }

            if inWiFiSection && line.contains("<key>SSID</key>") {
                // Find the next line with the SSID value
                if let ssidIndex = lines.firstIndex(of: line),
                   ssidIndex + 1 < lines.count {
                    let ssidLine = lines[ssidIndex + 1]
                    if let startRange = ssidLine.range(of: "<string>"),
                       let endRange = ssidLine.range(of: "</string>", options: .backwards) {
                        let ssid = ssidLine[startRange.upperBound..<endRange.lowerBound]
                        if !ssid.isEmpty {
                            return String(ssid)
                        }
                    }
                }
            }
        }

        return nil
    }
    #endif

    // MARK: - IP Discovery
    private static func primaryIPv4Address() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var wifi: [(String,String)] = [] // (name, ip)
        var ethernet: [(String,String)] = []
        var vpn: [(String,String)] = [] // (name, ip)
        var others: [(String,String)] = []

        // VPN interface name patterns
        let vpnPatterns = ["utun", "tun", "tap", "ppp", "ipsec", "vpn"]

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let flags = Int32(ifa.ifa_flags)
            guard (flags & IFF_UP) == IFF_UP else { continue }
            guard (flags & IFF_LOOPBACK) != IFF_LOOPBACK else { continue }
            guard ifa.ifa_addr.pointee.sa_family == sa_family_t(AF_INET) else { continue }
            var addr = ifa.ifa_addr.pointee
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let r = getnameinfo(&addr, socklen_t(addr.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            guard r == 0, let ip = String(validating: host, as: UTF8.self) else { continue }
            let name = String(cString: ifa.ifa_name)

            // Check if this is a VPN interface
            let isVPN = vpnPatterns.contains { name.hasPrefix($0) }
            if isVPN {
                vpn.append((name, ip))
            } else if name.hasPrefix("en") { // treat all en* as Wi‑Fi/Ethernet preference group
                wifi.append((name, ip))
            } else if name.hasPrefix("eth") {
                ethernet.append((name, ip))
            } else {
                others.append((name, ip))
            }
        }

        // Prefer local interfaces over VPN, even when VPN is active
        // Prefer en0 explicitly, then other en*, then eth*, then others, then VPN as last resort
        wifi.sort { (a,b) in
            if a.0 == "en0" { return true }
            if b.0 == "en0" { return false }
            return a.0 < b.0
        }
        ethernet.sort { $0.0 < $1.0 }
        if let chosen = wifi.first { return chosen.1 }
        if let chosen = ethernet.first { return chosen.1 }
        if let chosen = others.first { return chosen.1 }
        // Only use VPN as fallback if no local interfaces are available
        if !vpn.isEmpty {
            vpn.sort { $0.0 < $1.0 }
            return vpn.first?.1
        }
        return nil
    }

    private static func getAllIPAddresses() -> [(String, String, String)] { // (interface, ip, type)
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        var result: [(String, String, String)] = []

        let vpnPatterns = ["utun", "tun", "tap", "ppp", "ipsec", "vpn"]

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let flags = Int32(ifa.ifa_flags)
            guard (flags & IFF_UP) == IFF_UP else { continue }
            guard (flags & IFF_LOOPBACK) != IFF_LOOPBACK else { continue }
            guard ifa.ifa_addr.pointee.sa_family == sa_family_t(AF_INET) else { continue }
            var addr = ifa.ifa_addr.pointee
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let r = getnameinfo(&addr, socklen_t(addr.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            guard r == 0, let ip = String(validating: host, as: UTF8.self) else { continue }
            let name = String(cString: ifa.ifa_name)

            let isVPN = vpnPatterns.contains { name.hasPrefix($0) }
            let type = isVPN ? "VPN" : (name.hasPrefix("en") ? "WiFi" : (name.hasPrefix("eth") ? "Ethernet" : "Other"))
            result.append((name, ip, type))
        }
        return result
    }

    // MARK: - VPN Detection
    private static func detectVPN() -> Bool {
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return false }
        defer { freeifaddrs(ifaddr) }

        // VPN interface name patterns
        let vpnPatterns = [
            "utun",  // iOS/macOS VPN
            "tun",   // TUN devices
            "tap",   // TAP devices
            "ppp",   // PPP VPN
            "ipsec", // IPSec VPN
            "vpn"    // Generic VPN
        ]

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let flags = Int32(ifa.ifa_flags)
            guard (flags & IFF_UP) == IFF_UP else { continue }
            guard (flags & IFF_LOOPBACK) != IFF_LOOPBACK else { continue }

            let name = String(cString: ifa.ifa_name)
            for pattern in vpnPatterns {
                if name.hasPrefix(pattern) {
                    return true
                }
            }
        }
        return false
    }
}
#endif
