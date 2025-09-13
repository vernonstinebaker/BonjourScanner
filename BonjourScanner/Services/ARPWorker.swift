// ARPWorker.swift
// Performs ARP and network-heavy operations off the MainActor

import Foundation
import Darwin

actor ARPWorker {
#if os(macOS)
    private var activeProcesses: [ObjectIdentifier: Process] = [:]

    private func track(_ proc: Process) {
        activeProcesses[ObjectIdentifier(proc)] = proc
        proc.terminationHandler = { [weak self] p in
            Task { await self?.processDidTerminate(p) }
        }
    }

    private func processDidTerminate(_ proc: Process) {
        activeProcesses.removeValue(forKey: ObjectIdentifier(proc))
    }

    func cancelActiveProcesses() {
        let processes = activeProcesses.values
        for p in processes {
            if p.isRunning { p.terminate() }
        }
        activeProcesses.removeAll()
    }
#else
    func cancelActiveProcesses() { }
#endif
    // MARK: - Internal models
    private struct IPv4Address: Hashable, CustomStringConvertible {
        var octets: [UInt8]
        init(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) { octets = [a, b, c, d] }
        var description: String { "\(octets[0]).\(octets[1]).\(octets[2]).\(octets[3])" }
    }

    private struct MACAddress: Hashable, CustomStringConvertible {
        var bytes: [UInt8]
        init(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8, _ e: UInt8, _ f: UInt8) { bytes = [a, b, c, d, e, f] }
        var description: String { String(format: "%02x:%02x:%02x:%02x:%02x:%02x", bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5]) }
    }

    // MARK: - Public APIs (async)
    func getLocalIP() throws -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else {
            return nil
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
            let isLinkLocal = ip.hasPrefix("169.254.")
            candidates.append((ip: ip, name: name, isEnInterface: isEnInterface, isLinkLocal: isLinkLocal))
        }

        let prioritized = candidates.sorted { (a, b) -> Bool in
            if a.isLinkLocal != b.isLinkLocal { return !a.isLinkLocal }
            if a.isEnInterface != b.isEnInterface { return a.isEnInterface }
            return false
        }
        return prioritized.first?.ip
    }

    func calculateSubnetIPs(from ip: String) throws -> [String] {
        let components = ip.split(separator: ".")
        guard components.count == 4 else { throw BonjourScannerError.subnetCalculationFailed(ip: ip) }
        let baseIP = "\(components[0]).\(components[1]).\(components[2])."
        var ips: [String] = []
        for i in 1...254 {
            if i != Int(components[3]) ?? 0 {
                ips.append("\(baseIP)\(i)")
            }
        }
        return ips
    }

    func scanLocalSubnet() throws -> [String] {
        guard let localIP = try getLocalIP() else { throw BonjourScannerError.networkInterfaceNotFound }
        return try calculateSubnetIPs(from: localIP)
    }

    func getMAC(for ip: String) async throws -> String? {
        guard !ip.contains(":") else { throw BonjourScannerError.macLookupFailed(ip: ip) }

        if let mac = try getMACFromARP(for: ip) { return mac }
        triggerARPResolution(ip: ip)

        let delays: [UInt64] = [200_000_000, 500_000_000, 1_000_000_000] // ns
        for (index, delay) in delays.enumerated() {
            try await Task.sleep(nanoseconds: delay)
            if let mac = try getMACFromARP(for: ip) { return mac }
            if index == 1 { triggerARPResolutionAggressive(ip: ip) }
        }
        return nil
    }

    // MARK: - Internals
    private func arpTable() -> [IPv4Address: MACAddress] {
        var result: [IPv4Address: MACAddress] = [:]
        #if os(macOS)
        do {
            var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_DUMP, 0]
            var bufSize: size_t = 0
            if sysctl(&mib, UInt32(mib.count), nil, &bufSize, nil, 0) < 0 { return result }
            guard bufSize > 0 else { return result }
            let buf = UnsafeMutableRawPointer.allocate(byteCount: bufSize, alignment: 8)
            defer { buf.deallocate() }
            if sysctl(&mib, UInt32(mib.count), buf, &bufSize, nil, 0) < 0 { return result }
            var ptr = buf
            let end = buf.advanced(by: bufSize)
            func advancePast(sockaddr sa: sockaddr, from p: UnsafeRawPointer) -> UnsafeRawPointer {
                var len = Int(sa.sa_len)
                if len & 3 != 0 { len += 4 - (len & 3) }
                return p.advanced(by: len)
            }
            while ptr < end {
                let rtMsgSize = MemoryLayout<rt_msghdr>.size
                guard ptr.advanced(by: rtMsgSize) <= end else { break }
                let msg = ptr.assumingMemoryBound(to: rt_msghdr.self).pointee
                let msgLen = Int(msg.rtm_msglen)
                guard msgLen >= rtMsgSize && ptr.advanced(by: msgLen) <= end else { break }
                if (msg.rtm_flags & RTF_LLINFO) != 0 {
                    var dstIP: IPv4Address?
                    var gwMAC: MACAddress?
                    var saPtr = UnsafeRawPointer(ptr).advanced(by: MemoryLayout<rt_msghdr>.size)
                    for bit in 0..<RTAX_MAX where msg.rtm_addrs & (1 << bit) != 0 {
                        guard saPtr < end else { break }
                        let sa = saPtr.assumingMemoryBound(to: sockaddr.self).pointee
                        if sa.sa_family == UInt8(AF_INET) && bit == RTAX_DST {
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
                                dstIP = IPv4Address(UInt8((addr >> 24) & 0xff), UInt8((addr >> 16) & 0xff), UInt8((addr >> 8) & 0xff), UInt8(addr & 0xff))
                            }
                        }
                        if sa.sa_family == UInt8(AF_LINK) && bit == RTAX_GATEWAY {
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

    private func getMACFromARP(for ip: String) throws -> String? {
        let components = ip.split(separator: ".")
        guard components.count == 4 else { return nil }
        guard let a = UInt8(components[0]), let b = UInt8(components[1]), let c = UInt8(components[2]), let d = UInt8(components[3]) else { return nil }
        let targetIP = IPv4Address(a, b, c, d)
        let table = arpTable()
        if let mac = table[targetIP] { return mac.description }
        return try getMACFromARPCommand(ip: ip)
    }

    private func getMACFromARPCommand(ip: String) throws -> String? {
        #if os(macOS)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        proc.arguments = ["-n", ip]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            if proc.terminationStatus == 0 {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let output = String(data: data, encoding: .utf8) {
                    let lines = output.split(separator: "\n")
                    for line in lines {
                        if line.contains(ip) && line.contains("at") {
                            let parts = line.split(separator: " ")
                            if let macIndex = parts.firstIndex(of: "at"), macIndex + 1 < parts.count {
                                let macString = String(parts[macIndex + 1])
                                if macString.range(of: "^[0-9a-f]{2}(:[0-9a-f]{2}){5}$", options: .regularExpression) != nil {
                                    return macString
                                }
                            }
                        }
                    }
                }
            }
        } catch { }
        #endif
        return nil
    }

    private func triggerARPResolution(ip: String) {
        #if os(macOS)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/sbin/ping")
        proc.arguments = ["-c", "1", "-W", "500", ip]
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        track(proc)
        try? proc.run()
        #endif
    }

    private func triggerARPResolutionAggressive(ip: String) {
        #if os(macOS)
        let proc1 = Process()
        proc1.executableURL = URL(fileURLWithPath: "/sbin/ping")
        proc1.arguments = ["-c", "3", "-W", "200", ip]
        proc1.standardOutput = Pipe()
        proc1.standardError = Pipe()
        track(proc1)
        try? proc1.run()

        let proc2 = Process()
        proc2.executableURL = URL(fileURLWithPath: "/usr/sbin/arping")
        proc2.arguments = ["-c", "2", "-w", "1", ip]
        proc2.standardOutput = Pipe()
        proc2.standardError = Pipe()
        track(proc2)
        try? proc2.run()
        #endif
    }
}
