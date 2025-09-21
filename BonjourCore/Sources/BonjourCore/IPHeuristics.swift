import Foundation

/// Centralized IP heuristic utilities (BJS-10 groundwork).
/// Provides consistent selection & sorting priorities for IPv4 addresses.
public struct IPHeuristics {
    /// Returns a prioritized list of candidate IPv4 addresses (highest priority first).
    public static func prioritizedIPv4(_ ips: Set<String>) -> [String] {
        let ipv4 = ips.filter { !$0.contains(":") }
        return ipv4.sorted { a, b in
            let pa = priority(for: a)
            let pb = priority(for: b)
            if pa != pb { return pa > pb }
            return numericLess(a, b)
        }
    }

    /// Returns best IP for display based on priority rules.
    public static func bestDisplayIP(_ ips: Set<String>) -> String? {
        prioritizedIPv4(ips).first
    }

    /// Sort two devices by their primary IP (caller passes resolved primary IPs).
    public static func compareDevices(ip1: String, ip2: String) -> Bool {
        numericLess(ip1, ip2)
    }

    /// Assigns priority to an IPv4 address.
    private static func priority(for ip: String) -> Int {
        switch true {
        case ip.hasPrefix("192.168."): return 3
        case ip.hasPrefix("10."): return 2
        case ip.hasPrefix("172."):
            let parts = ip.split(separator: ".")
            if parts.count >= 2, let second = Int(parts[1]), (16...31).contains(second) { return 2 }
            return 1
        case ip.hasPrefix("127."): return 0
        case ip.hasPrefix("169.254."): return 0
        default: return 1
        }
    }

    /// Numeric IPv4 comparison (assumes valid dotted quads, falls back on lexical component count).
    private static func numericLess(_ a: String, _ b: String) -> Bool {
        let pa = a.split(separator: ".").compactMap { Int($0) }
        let pb = b.split(separator: ".").compactMap { Int($0) }
        for (x, y) in zip(pa, pb) where x != y { return x < y }
        return pa.count < pb.count
    }
}

extension Device {
    /// Delegates to centralized heuristics for display IP (maintains existing behavior).
    var centralizedBestIP: String? { IPHeuristics.bestDisplayIP(ips) }
}
