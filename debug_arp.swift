#!/usr/bin/env swift

import Foundation
import Darwin

// Simple test to check ARP table reading
struct IPv4Address: Hashable, CustomStringConvertible, Comparable {
    var octets: [UInt8]
    init(_ a: UInt8, _ b: UInt8, _ c: UInt8, _ d: UInt8) { octets = [a, b, c, d] }
    var description: String {
        return "\(octets[0]).\(octets[1]).\(octets[2]).\(octets[3])"
    }

    static func < (lhs: IPv4Address, rhs: IPv4Address) -> Bool {
        for i in 0..<4 {
            if lhs.octets[i] != rhs.octets[i] {
                return lhs.octets[i] < rhs.octets[i]
            }
        }
        return false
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

func arpTable() -> [IPv4Address: MACAddress] {
    var result: [IPv4Address: MACAddress] = [:]

    #if os(macOS)
    // Use sysctl on Darwin platforms
    var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_DUMP, 0]
    var bufSize: size_t = 0
    if sysctl(&mib, UInt32(mib.count), nil, &bufSize, nil, 0) < 0 {
        print("sysctl failed to get buffer size")
        return result
    }

    guard bufSize > 0 else {
        print("Buffer size is 0")
        return result
    }

    let buf = UnsafeMutableRawPointer.allocate(byteCount: bufSize, alignment: 8)
    defer { buf.deallocate() }

    if sysctl(&mib, UInt32(mib.count), buf, &bufSize, nil, 0) < 0 {
        print("sysctl failed to get data")
        return result
    }

    var ptr = buf
    let end = buf.advanced(by: bufSize)

    // align to 4-byte boundary
    func advancePast(sockaddr sa: sockaddr, from p: UnsafeRawPointer) -> UnsafeRawPointer {
        var len = Int(sa.sa_len)
        if len & 3 != 0 { len += 4 - (len & 3) }
        return p.advanced(by: len)
    }

    var entryCount = 0
    while ptr < end {
        // Bounds check for rt_msghdr
        let rtMsgSize = MemoryLayout<rt_msghdr>.size
        guard ptr.advanced(by: rtMsgSize) <= end else {
            print("Breaking due to bounds check failure")
            break
        }

        let msg = ptr.assumingMemoryBound(to: rt_msghdr.self).pointee

        // Validate message length
        let msgLen = Int(msg.rtm_msglen)
        guard msgLen >= rtMsgSize && ptr.advanced(by: msgLen) <= end else {
            print("Breaking due to message length validation failure")
            break
        }

        if (msg.rtm_flags & RTF_LLINFO) != 0 {
            var dstIP: IPv4Address?
            var gwMAC: MACAddress?

            var saPtr = UnsafeRawPointer(ptr).advanced(by: MemoryLayout<rt_msghdr>.size)

            for bit in 0..<RTAX_MAX where msg.rtm_addrs & (1 << bit) != 0 {
                // Bounds check before accessing memory
                guard saPtr < end else {
                    print("Breaking due to sockaddr bounds check")
                    break
                }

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
            if let ip = dstIP, let mac = gwMAC {
                result[ip] = mac
                entryCount += 1
                print("Found ARP entry: \(ip) -> \(mac)")
            }
        }

        ptr = ptr.advanced(by: msgLen)
    }
    print("Total ARP entries found: \(entryCount)")
    #endif

    return result
}

func getARPTable() -> [String: String] {
    let table = arpTable()
    var result: [String: String] = [:]

    for (ip, mac) in table {
        let ipString = "\(ip.octets[0]).\(ip.octets[1]).\(ip.octets[2]).\(ip.octets[3])"
        result[ipString] = mac.description
    }

    return result
}

print("Testing ARP table reading...")
let arpTableResult = getARPTable()
print("ARP table entries: \(arpTableResult.count)")
for (ip, mac) in arpTableResult.sorted(by: { $0.key < $1.key }) {
    print("  \(ip) -> \(mac)")
}