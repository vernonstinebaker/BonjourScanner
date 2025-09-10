import Foundation
import Combine
import Network
#if canImport(CoreWLAN)
import CoreWLAN
#endif
import Darwin

/// Provides current network SSID (when available) and a primary local IPv4 address.
/// macOS: Uses CoreWLAN for Wi‑Fi SSID. iOS: SSID generally unavailable without special entitlements.
/// Falls back gracefully and updates periodically and on path changes.
final class NetworkInfoService: ObservableObject {
    @Published var ssid: String = "—"
    @Published var primaryIPAddress: String = "—"

    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "NetworkInfoService.queue")
    private var ticker: AnyCancellable?

    init(refreshInterval: TimeInterval = 15) {
        update()
        monitor = NWPathMonitor()
        monitor?.pathUpdateHandler = { [weak self] _ in self?.update() }
        monitor?.start(queue: queue)
        ticker = Timer.publish(every: refreshInterval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.update() }
    }

    private func update() {
        #if os(macOS)
        if let iface = CWWiFiClient.shared().interface(), let current = iface.ssid(), !current.isEmpty {
            if ssid != current { DispatchQueue.main.async { self.ssid = current } }
        }
        #endif
        if let ip = Self.primaryIPv4Address(), ip != primaryIPAddress {
            DispatchQueue.main.async { self.primaryIPAddress = ip }
        }
    }

    // MARK: - IP Discovery
    private static func primaryIPv4Address() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var wifi: [(String,String)] = [] // (name, ip)
        var ethernet: [(String,String)] = []
        var others: [(String,String)] = []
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
            if name.hasPrefix("en") { // treat all en* as Wi‑Fi/Ethernet preference group, refine by ordering
                wifi.append((name, ip))
            } else if name.hasPrefix("eth") {
                ethernet.append((name, ip))
            } else {
                others.append((name, ip))
            }
        }
        // Prefer en0 explicitly, then other en*, then eth*, then others
        wifi.sort { (a,b) in
            if a.0 == "en0" { return true }
            if b.0 == "en0" { return false }
            return a.0 < b.0
        }
        ethernet.sort { $0.0 < $1.0 }
        if let chosen = wifi.first { return chosen.1 }
        if let chosen = ethernet.first { return chosen.1 }
        if let chosen = others.first { return chosen.1 }
        return nil
    }
}
