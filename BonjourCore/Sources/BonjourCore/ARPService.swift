// ARPService.swift
// Handles ARP scanning, MAC address lookup, and network operations

import Foundation
import Darwin

// MARK: - Interface Segregation: Network Protocols

/// Protocol for IP address operations
public protocol IPAddressResolver {
    func getLocalIP() throws -> String?
    func getSubnetIPs(for ip: String) throws -> [String]
}

/// Protocol for MAC address operations
public protocol MACAddressResolver {
    func getMAC(for ip: String) throws -> String?
    func getVendor(from mac: String, completion: @Sendable @escaping (String?) -> Void)
    func getVendorSync(from mac: String) throws -> String? // For backward compatibility
}

/// Protocol for device discovery
public protocol DeviceDiscoverer {
    func discoverDevice(at ip: String) throws -> (mac: String?, vendor: String?)
}

/// Combined protocol for full network scanning
public protocol ARPServiceProtocol: IPAddressResolver, MACAddressResolver, DeviceDiscoverer {}

/// Handles network scanning operations including ARP, MAC lookup, and subnet discovery
public final class ARPService: ARPServiceProtocol, Sendable {
    // MARK: - ARPCache (hybrid sync/async)
    // Provides TTL-backed caching for local IP (30s) and per-subnet IP lists (5m).
    // Sync callers get a fast path (may return stale while a refresh occurs in background).
    // Async callers can force refresh and await fresh values.
    actor ARPCache {
        struct LocalIPEntry { let ip: String; let timestamp: Date }
        struct SubnetEntry { let ips: [String]; let timestamp: Date }
        private var local: LocalIPEntry?
        private var subnets: [String: SubnetEntry] = [:]
        let localTTL: TimeInterval = 30
        let subnetTTL: TimeInterval = 300

        func getLocal(now: Date = Date()) -> (ip: String?, expired: Bool) {
            if let entry = local {
                let expired = now.timeIntervalSince(entry.timestamp) >= localTTL
                return (entry.ip, expired)
            }
            return (nil, true)
        }
        func updateLocal(_ ip: String, now: Date = Date()) { local = LocalIPEntry(ip: ip, timestamp: now) }

        func getSubnet(key: String, now: Date = Date()) -> (ips: [String]?, expired: Bool) {
            if let entry = subnets[key] {
                let expired = now.timeIntervalSince(entry.timestamp) >= subnetTTL
                return (entry.ips, expired)
            }
            return (nil, true)
        }
        func updateSubnet(key: String, ips: [String], now: Date = Date()) { subnets[key] = SubnetEntry(ips: ips, timestamp: now) }
    }

    private let cache = ARPCache()

    private let ouiLoader = OUILoader()
     private let worker: ARPWorker
     private let simulatedSubnetIPs: [String]?
     private let simulatedDiscover: (@Sendable (String) async throws -> (String?, String?))?


    public init(simulatedSubnetIPs: [String]? = nil, simulatedDiscover: (@Sendable (String) async throws -> (String?, String?))? = nil) {
        self.worker = ARPWorker()
        self.simulatedSubnetIPs = simulatedSubnetIPs
        self.simulatedDiscover = simulatedDiscover
    }

    init(worker: ARPWorker) {
        self.worker = worker
        self.simulatedSubnetIPs = nil
        self.simulatedDiscover = nil
    }

    // MARK: - ARP Table Structures

    struct IPv4Address: Hashable, CustomStringConvertible {
        var octets: [UInt8]
        init(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) { octets = [a, b, c, d] }
        var description: String {
            return "\(octets[0]).\(octets[1]).\(octets[2]).\(octets[3])"
        }
    }

    struct MACAddress: Hashable, CustomStringConvertible {
        var bytes: [UInt8]
        init(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8, _ e: UInt8, _ f: UInt8) {
            bytes = [a, b, c, d, e, f]
        }
        var description: String {
            return String(format: "%02x:%02x:%02x:%02x:%02x:%02x", bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5])
        }
    }

    /// Returns the current kernel ARP cache
    private func arpTable() -> [IPv4Address: MACAddress] {
        var result: [IPv4Address: MACAddress] = [:]

        #if os(macOS)
        do {
            // Use sysctl on Darwin platforms
            var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_DUMP, 0]
            var bufSize: size_t = 0
            if sysctl(&mib, UInt32(mib.count), nil, &bufSize, nil, 0) < 0 { return result }

            guard bufSize > 0 else { return result }

            let buf = UnsafeMutableRawPointer.allocate(byteCount: bufSize, alignment: 8)
            defer { buf.deallocate() }

            if sysctl(&mib, UInt32(mib.count), buf, &bufSize, nil, 0) < 0 { return result }

            var ptr = buf
            let end = buf.advanced(by: bufSize)

        // align to 4-byte boundary
        func advancePast(sockaddr sa: sockaddr, from p: UnsafeRawPointer) -> UnsafeRawPointer {
            var len = Int(sa.sa_len)
            if len & 3 != 0 { len += 4 - (len & 3) }
            return p.advanced(by: len)
        }

        while ptr < end {
            // Bounds check for rt_msghdr
            let rtMsgSize = MemoryLayout<rt_msghdr>.size
            guard ptr.advanced(by: rtMsgSize) <= end else { break }

            let msg = ptr.assumingMemoryBound(to: rt_msghdr.self).pointee

            // Validate message length
            let msgLen = Int(msg.rtm_msglen)
            guard msgLen >= rtMsgSize && ptr.advanced(by: msgLen) <= end else { break }

            if (msg.rtm_flags & RTF_LLINFO) != 0 {
                var dstIP: IPv4Address?
                var gwMAC: MACAddress?

                var saPtr = UnsafeRawPointer(ptr).advanced(by: MemoryLayout<rt_msghdr>.size)

                for bit in 0..<RTAX_MAX where msg.rtm_addrs & (1 << bit) != 0 {
                    // Bounds check before accessing memory
                    guard saPtr < end else { break }

                    let sa = saPtr.assumingMemoryBound(to: sockaddr.self).pointee

                    if sa.sa_family == UInt8(AF_INET) && bit == RTAX_DST {
                        // Validate sockaddr length matches sockaddr_in size
                        let saLen = Int(sa.sa_len)
                        let sockaddrInSize = MemoryLayout<sockaddr_in>.size
                        guard saLen >= sockaddrInSize && saPtr.advanced(by: saLen) <= end else {
                            saPtr = advancePast(sockaddr: sa, from: saPtr)
                            continue
                        }

                        saPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { sinPtr in
                            let sin = sinPtr.pointee
                            var addr = sin.sin_addr.s_addr
                            #if _endian(little)
                            addr = addr.byteSwapped
                            #endif
                            dstIP = IPv4Address(UInt8((addr >> 24) & 0xff),
                                                UInt8((addr >> 16) & 0xff),
                                                UInt8((addr >> 8) & 0xff),
                                                UInt8(addr & 0xff))
                        }
                    }

                    if sa.sa_family == UInt8(AF_LINK) && bit == RTAX_GATEWAY {
                        // Validate sockaddr length matches sockaddr_dl size
                        let saLen = Int(sa.sa_len)
                        let sockaddrDlSize = MemoryLayout<sockaddr_dl>.size
                        guard saLen >= sockaddrDlSize && saPtr.advanced(by: saLen) <= end else {
                            saPtr = advancePast(sockaddr: sa, from: saPtr)
                            continue
                        }

                        saPtr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { sdlPtr in
                            let sdl = sdlPtr.pointee
                            let macLen = Int(sdl.sdl_alen)
                            guard macLen == 6 else {
                                saPtr = advancePast(sockaddr: sa, from: saPtr)
                                return
                            }

                            let dataOffset = MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data)!
                            let base = saPtr.advanced(by: dataOffset + Int(sdl.sdl_nlen) + Int(sdl.sdl_slen))

                            // Bounds check for MAC address data
                            guard base.advanced(by: 6) <= end else {
                                saPtr = advancePast(sockaddr: sa, from: saPtr)
                                return
                            }

                            let bytes = base.assumingMemoryBound(to: UInt8.self)
                            gwMAC = MACAddress(bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5])
                        }
                    }
                    saPtr = advancePast(sockaddr: sa, from: saPtr)
                }
                if let ip = dstIP, let mac = gwMAC { result[ip] = mac }
            }

            ptr = ptr.advanced(by: msgLen)
        }
        }
        #endif

        return result
    }

    // MARK: - Subnet Scanning

    /// Scans the local subnet for devices using ARP
    public func scanLocalSubnet() throws -> [String] {
        guard let localIP = try getLocalIP() else {
            throw BonjourScannerError.networkInterfaceNotFound
        }
        return try calculateSubnetIPs(from: localIP)
    }

    /// Gets all IP addresses in the same subnet as the given IP
    public func getSubnetIPs(for ip: String) throws -> [String] {
        return try calculateSubnetIPs(from: ip)
    }

    /// Gets the local IP address for the primary network interface
    public func getLocalIP() throws -> String? {
        // Fast path: return cached value if still valid
        // Fast path: attempt to read cached value synchronously (may return stale)
        let fast = getCachedLocalIPFastPath()
        if let ip = fast.ip, !fast.expired { return ip }
        // Compute synchronously (legacy sync API expectation); update cache asynchronously
        let computed = try computeLocalIP()
        if let ip = computed { Task { await cache.updateLocal(ip) } }
        return computed
    }

    // Internal: synchronous computation (duplicated with ARPWorker logic)
    private func computeLocalIP() throws -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { throw BonjourScannerError.networkInterfaceNotFound }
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
            guard r == 0 else { continue }
            let ip = String(decoding: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            let name = String(decoding: Data(bytes: ifa.ifa_name, count: strlen(ifa.ifa_name)), as: UTF8.self)
            let isEnInterface = name.hasPrefix("en")
            let isLinkLocal = ip.hasPrefix("169.254.")
            candidates.append((ip: ip, name: name, isEnInterface: isEnInterface, isLinkLocal: isLinkLocal))
        }
        let prioritized = candidates.sorted { a, b in
            if a.isLinkLocal != b.isLinkLocal { return !a.isLinkLocal }
            if a.isEnInterface != b.isEnInterface { return a.isEnInterface }
            return false
        }
        return prioritized.first?.ip
    }

    private func getCachedLocalIPFastPath() -> (ip: String?, expired: Bool) {
        // Deprecated synchronous fast path removed to avoid main-thread blocking.
        // Always force expiration so synchronous callers trigger computeLocalIP().
        return (nil, true)
    }

    // Async variant allowing forced refresh
    public func getLocalIPAsync(forceRefresh: Bool = false) async throws -> String? {
        let cached = await cache.getLocal()
        if let ip = cached.ip, !cached.expired, !forceRefresh { return ip }
        if let ip = try await worker.getLocalIP() { await cache.updateLocal(ip); return ip }
        return nil
    }

    public func refreshLocalIPIfStale() async {
        let cached = await cache.getLocal()
        if cached.expired {
            if let ip = try? await worker.getLocalIP() { await cache.updateLocal(ip) }
        }
    }

    /// Calculates all IP addresses in the same subnet as the given IP
    public func calculateSubnetIPs(from ip: String) throws -> [String] {
        let fast = getCachedSubnetFastPath(ip: ip)
        if let ips = fast.ips, !fast.expired { return ips }
        let computed = try computeSubnetIPs(ip: ip)
        Task { await cache.updateSubnet(key: ip, ips: computed) }
        return computed
    }

    private func computeSubnetIPs(ip: String) throws -> [String] {
        let components = ip.split(separator: ".")
        guard components.count == 4 else { throw BonjourScannerError.subnetCalculationFailed(ip: ip) }
        let baseIP = "\(components[0]).\(components[1]).\(components[2])."
        var ips: [String] = []
        for i in 1...254 { if i != Int(components[3]) ?? 0 { ips.append("\(baseIP)\(i)") } }
        return ips
    }

    private func getCachedSubnetFastPath(ip: String) -> (ips: [String]?, expired: Bool) {
        // Deprecated synchronous subnet fast path removed (eliminates blocking semaphore usage).
        return (nil, true)
    }

    public func calculateSubnetIPsAsync(from ip: String, forceRefresh: Bool = false) async throws -> [String] {
        let cached = await cache.getSubnet(key: ip)
        if let ips = cached.ips, !cached.expired, !forceRefresh { return ips }
        let fresh = try await worker.calculateSubnetIPs(from: ip)
        await cache.updateSubnet(key: ip, ips: fresh)
        return fresh
    }

    // MARK: - MAC Address Operations

    /// Attempts to discover a device at the given IP address via ARP
    @available(*, deprecated, message: "Synchronous API removed; use async discoverDevice instead")
    public func discoverDevice(at ip: String) throws -> (mac: String?, vendor: String?) {
        // Deprecated synchronous path no longer supported
        throw BonjourScannerError.arpResolutionFailed(ip: ip)
    }

    /// Gets MAC address for an IP address, triggering ARP resolution if needed
    @available(*, deprecated, message: "Synchronous API removed; use async getMAC instead")
    public func getMAC(for ip: String) throws -> String? {
        guard !ip.contains(":") else {
            throw BonjourScannerError.macLookupFailed(ip: ip)
        }

        // Deprecated synchronous path no longer supported
        throw BonjourScannerError.macLookupFailed(ip: ip)
    }

    /// Triggers ARP resolution by sending a ping to the target IP
    private func triggerARPResolution(ip: String) {
        #if os(macOS)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/sbin/ping")
        proc.arguments = ["-c", "1", "-W", "500", ip] // Send 1 packet with 500ms timeout

        proc.standardOutput = Pipe()
        proc.standardError = Pipe()

        do {
            try proc.run()
            // Don't wait for completion, just let it run in background
        } catch {
            // Silently fail
        }
        #endif
    }

    /// Triggers more aggressive ARP resolution for stubborn devices
    private func triggerARPResolutionAggressive(ip: String) {
        #if os(macOS)
        // Try multiple approaches to trigger ARP resolution

        // 1. Send multiple pings with shorter timeout
        let proc1 = Process()
        proc1.executableURL = URL(fileURLWithPath: "/sbin/ping")
        proc1.arguments = ["-c", "3", "-W", "200", ip] // Send 3 packets with 200ms timeout

        // 2. Try using arping if available (more direct ARP)
        let proc2 = Process()
        proc2.executableURL = URL(fileURLWithPath: "/usr/sbin/arping")
        proc2.arguments = ["-c", "2", "-w", "1", ip] // Send 2 ARP requests with 1 second timeout

        proc1.standardOutput = Pipe()
        proc1.standardError = Pipe()
        proc2.standardOutput = Pipe()
        proc2.standardError = Pipe()

        do {
            try proc1.run()
            // Try arping if available, but don't fail if it's not
            try? proc2.run()
        } catch {
            // Silently fail
        }
        #endif
    }

    /// Gets MAC address from ARP table for the given IP using sysctl
    private func getMACFromARP(for ip: String) throws -> String? {
        // Parse IP address
        let components = ip.split(separator: ".")
        guard components.count == 4 else {
            return nil
        }

        guard let a = UInt8(components[0]),
              let b = UInt8(components[1]),
              let c = UInt8(components[2]),
              let d = UInt8(components[3]) else {
            return nil
        }

        let targetIP = IPv4Address(a, b, c, d)
        let table = arpTable()

        if let mac = table[targetIP] {
            return mac.description
        } else {
            // Also try alternative ARP lookup using command line as fallback
            return try getMACFromARPCommand(ip: ip)
        }
    }

    /// Fallback MAC lookup using arp command line tool
    private func getMACFromARPCommand(ip: String) throws -> String? {
        #if os(macOS)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        proc.arguments = ["-n", ip] // -n prevents DNS lookups

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()

        do {
            try proc.run()
            proc.waitUntilExit()

            if proc.terminationStatus == 0 {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let output = String(data: data, encoding: .utf8) {
                    // Parse output like: "192.168.1.100 (192.168.1.100) at 00:11:22:33:44:55 on en0 ifscope [ethernet]"
                    let lines = output.split(separator: "\n")
                    for line in lines {
                        if line.contains(ip) && line.contains("at") {
                            let parts = line.split(separator: " ")
                            if let macIndex = parts.firstIndex(of: "at"),
                               macIndex + 1 < parts.count {
                                let macString = String(parts[macIndex + 1])
                                // Validate MAC format
                                if macString.range(of: "^[0-9a-f]{2}(:[0-9a-f]{2}){5}$", options: .regularExpression) != nil {
                                    return macString
                                }
                            }
                        }
                    }
                }
            }
        } catch {
            // Silently fail, fallback didn't work
        }
        #endif
        return nil
    }



    /// Gets vendor information for a MAC address using OUI lookup (async)
    public func getVendor(from mac: String, completion: @Sendable @escaping (String?) -> Void) {
        ouiLoader.getVendor(for: mac, completion: completion)
    }

    /// Gets vendor information for a MAC address using OUI lookup (sync - use with caution)
    public func getVendorSync(from mac: String) throws -> String? {
        let vendor = ouiLoader.getVendorSync(for: mac)
        if vendor == nil {
            throw BonjourScannerError.vendorLookupFailed(mac: mac)
        }
        return vendor
    }

    /// Gets the current ARP table as a dictionary of IP to MAC mappings
    public func getARPTable() -> [String: String] {
        let table = arpTable()
        var result: [String: String] = [:]

        for (ip, mac) in table {
            let ipString = "\(ip.octets[0]).\(ip.octets[1]).\(ip.octets[2]).\(ip.octets[3])"
            result[ipString] = mac.description
        }

        return result
    }

    // MARK: - Async Shims (Phase 3)

    // Renamed: primary async API (formerly getMACAsync)
    public func getMAC(for ip: String) async throws -> String? {
        try await worker.getMAC(for: ip)
    }

    // Renamed: primary async API (formerly discoverDeviceAsync)
    public func cancelActiveARPProcesses() async { await worker.cancelActiveProcesses() }

    public func discoverDevice(at ip: String) async throws -> (mac: String?, vendor: String?) {
        if let simulatedDiscover = simulatedDiscover {
            let (mac, vendor) = try await simulatedDiscover(ip)
            return (mac: mac, vendor: vendor)
        }
        let mac = try await worker.getMAC(for: ip)
        let vendor = mac.flatMap { try? self.getVendorSync(from: $0) }
        return (mac: mac, vendor: vendor)
    }
}
