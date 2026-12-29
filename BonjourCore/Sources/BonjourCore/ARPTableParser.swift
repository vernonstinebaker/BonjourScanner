import Darwin
import Foundation

/// Shared low-level network interface and macOS routing-table ARP parser.
enum ARPTableParser {
    struct IPv4Key: Hashable, CustomStringConvertible, Sendable {
        let first: UInt8
        let second: UInt8
        let third: UInt8
        let fourth: UInt8

        init(_ first: UInt8, _ second: UInt8, _ third: UInt8, _ fourth: UInt8) {
            self.first = first
            self.second = second
            self.third = third
            self.fourth = fourth
        }

        var description: String {
            "\(first).\(second).\(third).\(fourth)"
        }
    }

    private struct InterfaceCandidate {
        let ip: String
        let isEnInterface: Bool
        let isLinkLocal: Bool
    }

    static func primaryLocalIPv4() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var candidates: [InterfaceCandidate] = []
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            let flags = Int32(ifa.ifa_flags)
            guard
                (flags & IFF_UP) == IFF_UP,
                (flags & IFF_LOOPBACK) != IFF_LOOPBACK,
                ifa.ifa_addr.pointee.sa_family == sa_family_t(AF_INET) else { continue }

            var addr = ifa.ifa_addr.pointee
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let status = getnameinfo(
                &addr,
                socklen_t(addr.sa_len),
                &host,
                socklen_t(host.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            let nameData = Data(bytes: ifa.ifa_name, count: strlen(ifa.ifa_name))
            guard
                status == 0,
                let ip = String(bytes: host.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, encoding: .utf8),
                let name = String(data: nameData, encoding: .utf8) else { continue }
            candidates.append(
                InterfaceCandidate(
                    ip: ip,
                    isEnInterface: name.hasPrefix("en"),
                    isLinkLocal: ip.hasPrefix("169.254.")
                )
            )
        }

        let prioritized = candidates.sorted { lhs, rhs in
            if lhs.isLinkLocal != rhs.isLinkLocal { return !lhs.isLinkLocal }
            if lhs.isEnInterface != rhs.isEnInterface { return lhs.isEnInterface }
            return false
        }
        return prioritized.first?.ip
    }

    static func readRoutingARPTable() -> [String: String] {
        #if os(macOS)
            var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_DUMP, 0]
            var bufSize: size_t = 0
            guard sysctl(&mib, UInt32(mib.count), nil, &bufSize, nil, 0) >= 0, bufSize > 0 else {
                return [:]
            }
            let buf = UnsafeMutableRawPointer.allocate(byteCount: bufSize, alignment: 8)
            defer { buf.deallocate() }
            guard sysctl(&mib, UInt32(mib.count), buf, &bufSize, nil, 0) >= 0 else {
                return [:]
            }
            return parseRoutingBuffer(buf, byteCount: bufSize)
        #else
            return [:]
        #endif
    }

    #if os(macOS)
        private static func parseRoutingBuffer(_ buf: UnsafeMutableRawPointer, byteCount: Int) -> [String: String] {
            var result: [String: String] = [:]
            var ptr = buf
            let end = buf.advanced(by: byteCount)

            while ptr < end {
                let rtm = ptr.assumingMemoryBound(to: rt_msghdr.self).pointee
                let msgLen = Int(rtm.rtm_msglen)
                guard msgLen > 0, ptr.advanced(by: msgLen) <= end else { break }
                if (rtm.rtm_flags & RTF_LLINFO) != 0, let entry = parseRouteMessage(at: ptr, rtm: rtm, end: end) {
                    result[entry.0] = entry.1
                }
                ptr = ptr.advanced(by: msgLen)
            }
            return result
        }

        private static func parseRouteMessage(
            at ptr: UnsafeMutableRawPointer,
            rtm: rt_msghdr,
            end: UnsafeMutableRawPointer
        ) -> (String, String)? {
            var saPtr = ptr.advanced(by: MemoryLayout<rt_msghdr>.size)
            var dstIP: String?
            var gwMAC: String?

            for bit in 0 ..< RTAX_MAX where (rtm.rtm_addrs & (1 << bit)) != 0 {
                guard saPtr < end else { break }
                let sa = saPtr.assumingMemoryBound(to: sockaddr.self).pointee
                if sa.sa_family == UInt8(AF_INET), bit == RTAX_DST {
                    dstIP = parseIPv4(from: saPtr, sockaddr: sa, end: end)
                } else if sa.sa_family == UInt8(AF_LINK), bit == RTAX_GATEWAY {
                    gwMAC = parseLinkMAC(from: saPtr, sockaddr: sa, end: end)
                }
                saPtr = advancePast(sockaddr: sa, from: saPtr)
            }
            guard let dstIP, let gwMAC else { return nil }
            return (dstIP, gwMAC)
        }

        private static func parseIPv4(
            from saPtr: UnsafeMutableRawPointer,
            sockaddr sa: sockaddr,
            end: UnsafeMutableRawPointer
        ) -> String? {
            let saLen = Int(sa.sa_len)
            guard saLen >= MemoryLayout<sockaddr_in>.size, saPtr.advanced(by: saLen) <= end else { return nil }
            let sin = saPtr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee }
            var addr = sin.sin_addr.s_addr
            #if _endian(little)
                addr = addr.byteSwapped
            #endif
            let key = IPv4Key(
                UInt8((addr >> 24) & 0xFF),
                UInt8((addr >> 16) & 0xFF),
                UInt8((addr >> 8) & 0xFF),
                UInt8(addr & 0xFF)
            )
            return key.description
        }

        private static func parseLinkMAC(
            from saPtr: UnsafeMutableRawPointer,
            sockaddr sa: sockaddr,
            end: UnsafeMutableRawPointer
        ) -> String? {
            let saLen = Int(sa.sa_len)
            guard
                saLen >= MemoryLayout<sockaddr_dl>.size,
                saPtr.advanced(by: saLen) <= end,
                let dataOffset = MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data) else { return nil }
            let sdl = saPtr.withMemoryRebound(to: sockaddr_dl.self, capacity: 1) { $0.pointee }
            guard Int(sdl.sdl_alen) == 6 else { return nil }
            let base = saPtr.advanced(by: dataOffset + Int(sdl.sdl_nlen) + Int(sdl.sdl_slen))
            guard base.advanced(by: 6) <= end else { return nil }
            let bytes = base.assumingMemoryBound(to: UInt8.self)
            return String(
                format: "%02x:%02x:%02x:%02x:%02x:%02x",
                bytes[0],
                bytes[1],
                bytes[2],
                bytes[3],
                bytes[4],
                bytes[5]
            )
        }

        private static func advancePast(
            sockaddr sa: sockaddr,
            from ptr: UnsafeMutableRawPointer
        ) -> UnsafeMutableRawPointer {
            let len = Int(sa.sa_len)
            guard len > 0 else { return ptr.advanced(by: MemoryLayout<Int>.size) }
            let step = (len + (MemoryLayout<Int>.size - 1)) & ~(MemoryLayout<Int>.size - 1)
            return ptr.advanced(by: step)
        }
    #endif
}
