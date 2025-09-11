// NetworkScanner.swift
// Handles ARP scanning, MAC address lookup, and network operations

import Foundation

/// Handles network scanning operations including ARP, MAC lookup, and subnet discovery
public class NetworkScanner {
    private let ouiLoader = OUILoader()

    // Performance optimization: cache for expensive operations
    private var localIPCache: (ip: String, timestamp: Date)?
    private var subnetCache: [String: (ips: [String], timestamp: Date)] = [:]

    public init() {}

    // MARK: - Subnet Scanning

    /// Scans the local subnet for devices using ARP
    public func scanLocalSubnet() throws -> [String] {
        let localIP = try getLocalIP()
        return try calculateSubnetIPs(from: localIP)
    }

    /// Gets the local IP address for the primary network interface
    public func getLocalIP() throws -> String {
        // Performance optimization: cache local IP for 30 seconds
        if let cached = localIPCache, Date().timeIntervalSince(cached.timestamp) < 30 {
            return cached.ip
        }

        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else {
            throw BonjourScannerError.networkInterfaceNotFound
        }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let flags = Int32(ifa.ifa_flags)
            guard (flags & IFF_UP) == IFF_UP else { continue }
            guard (flags & IFF_LOOPBACK) != IFF_LOOPBACK else { continue }
            guard ifa.ifa_addr.pointee.sa_family == sa_family_t(AF_INET) else { continue }

            var addr = ifa.ifa_addr.pointee
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let r = getnameinfo(&addr, socklen_t(addr.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            guard r == 0, let ip = String(validatingUTF8: host) else { continue }

            let name = String(cString: ifa.ifa_name)
            if name.hasPrefix("en") { // Prefer Ethernet/WiFi interfaces
                localIPCache = (ip: ip, timestamp: Date())
                return ip
            }
        }
        throw BonjourScannerError.networkInterfaceNotFound
    }

    /// Calculates all IP addresses in the same subnet as the given IP
    public func calculateSubnetIPs(from ip: String) throws -> [String] {
        // Performance optimization: cache subnet calculations for 5 minutes
        if let cached = subnetCache[ip], Date().timeIntervalSince(cached.timestamp) < 300 {
            return cached.ips
        }

        let components = ip.split(separator: ".")
        guard components.count == 4 else {
            throw BonjourScannerError.subnetCalculationFailed(ip: ip)
        }

        let baseIP = "\(components[0]).\(components[1]).\(components[2])."
        var ips: [String] = []

        // Scan .1 to .254 (excluding .0 and .255 which are network/broadcast)
        for i in 1...254 {
            if i != Int(components[3]) ?? 0 { // Exclude our own IP
                ips.append("\(baseIP)\(i)")
            }
        }

        // Cache the result
        subnetCache[ip] = (ips: ips, timestamp: Date())
        return ips
    }

    // MARK: - MAC Address Operations

    /// Attempts to discover a device at the given IP address via ARP
    public func discoverDevice(at ip: String) throws -> (mac: String?, vendor: String?) {
        // Trigger ARP resolution
        #if os(macOS)
        triggerARPResolution(ip: ip)
        #endif

        // Wait a moment for ARP resolution
        Thread.sleep(forTimeInterval: 0.1)

        // Try to get MAC address
        guard let mac = try getMACFromARP(for: ip) else {
            throw BonjourScannerError.arpResolutionFailed(ip: ip)
        }

        let vendor = try getVendor(from: mac)
        return (mac: mac, vendor: vendor)
    }

    /// Gets MAC address for an IP address, triggering ARP resolution if needed
    public func getMAC(for ip: String) throws -> String? {
        print("DEBUG: getMAC called for IP: \(ip)")
        guard !ip.contains(":") else {
            print("DEBUG: Skipping IPv6 address: \(ip)")
            throw BonjourScannerError.macLookupFailed(ip: ip)
        }

        // First try to get existing ARP entry
        print("DEBUG: Trying to get existing ARP entry for \(ip)")
        if let mac = try getMACFromARP(for: ip) {
            print("DEBUG: Found existing MAC for \(ip): \(mac)")
            return mac
        }

        // If no entry exists, trigger ARP resolution
        #if os(macOS)
        print("DEBUG: No existing ARP entry, triggering ARP resolution for \(ip)")
        triggerARPResolution(ip: ip)

        // Wait for ARP resolution and try again
        print("DEBUG: Waiting 2 seconds for ARP resolution...")
        Thread.sleep(forTimeInterval: 2.0)
        print("DEBUG: Retrying ARP lookup after resolution")
        return try getMACFromARP(for: ip)
        #else
        throw BonjourScannerError.macLookupFailed(ip: ip)
        #endif
    }

    #if os(macOS)
    /// Triggers ARP resolution by sending a dummy packet to the target IP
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
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        _ = withUnsafePointer(to: &one) { b in
                            sendto(sock, b, 1, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
                close(sock)
            }
        }
    }
    #endif

    /// Gets MAC address from ARP table for the given IP
    private func getMACFromARP(for ip: String) throws -> String? {
        #if os(macOS)
        print("DEBUG: Executing ARP command for IP: \(ip)")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        proc.arguments = ["-n", ip]
        let pipe = Pipe()
        proc.standardOutput = pipe

        do {
            try proc.run()
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let out = String(data: data, encoding: .utf8) else {
                print("DEBUG: Failed to read ARP command output")
                throw BonjourScannerError.arpCommandFailed(output: "Unable to read command output")
            }
            print("DEBUG: ARP command exit code: \(proc.terminationStatus)")
            return try parseMAC(from: out)
        } catch {
            print("DEBUG: ARP command execution failed: \(error.localizedDescription)")
            throw BonjourScannerError.arpCommandFailed(output: error.localizedDescription)
        }
        #else
        throw BonjourScannerError.macLookupFailed(ip: ip)
        #endif
    }

    /// Parses MAC address from arp command output
    private func parseMAC(from output: String) throws -> String? {
        guard !output.contains("incomplete") else {
            print("DEBUG: ARP output contains 'incomplete', no MAC available")
            return nil
        }

        // Look for MAC address pattern anywhere in the output
        // Allow 1-2 hex characters per octet to handle cases like "0" instead of "00"
        let macRegex = try NSRegularExpression(pattern: "[0-9a-fA-F]{1,2}(:[0-9a-fA-F]{1,2}){5}", options: [])
        let nsString = output as NSString
        let matches = macRegex.matches(in: output, options: [], range: NSRange(location: 0, length: nsString.length))

        print("DEBUG: ARP output: '\(output)'")
        print("DEBUG: Found \(matches.count) MAC address matches")

        if let firstMatch = matches.first {
            let macAddress = nsString.substring(with: firstMatch.range)
            print("DEBUG: Extracted MAC address: '\(macAddress)'")
            return macAddress
        }

        // If we can't parse it, but the output doesn't contain "incomplete", return nil
        print("DEBUG: No MAC address found in ARP output")
        return nil

        throw BonjourScannerError.arpCommandFailed(output: output)
    }

    /// Gets vendor information for a MAC address using OUI lookup
    public func getVendor(from mac: String) throws -> String? {
        let vendor = ouiLoader.getVendor(for: mac)
        if vendor == nil {
            throw BonjourScannerError.vendorLookupFailed(mac: mac)
        }
        return vendor
    }
}