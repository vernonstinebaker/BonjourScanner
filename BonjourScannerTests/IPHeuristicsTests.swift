@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

@MainActor
struct IPHeuristicsTests {
    @Test func testBestDisplayIPPriorityOrdering() {
        // Mixed set: localhost, link-local, public, private ranges
        let ips: Set<String> = [
            "127.0.0.1",       // lowest
            "169.254.10.20",  // low
            "8.8.8.8",        // medium (public)
            "172.15.1.5",     // medium (non-private 172.*)
            "172.16.0.1",     // private block
            "172.31.255.255", // private block
            "192.168.1.100",  // private
            "10.0.0.2"         // private
        ]
        let best = IPHeuristics.bestDisplayIP(ips)
        // Expect one of the highest-priority private IPs; priority ordering inside bucket is numeric ascending.
        #expect(best == "10.0.0.2" || best == "172.16.0.1" || best == "172.31.255.255" || best == "192.168.1.100")
    }

    @Test func testPrioritizedIPv4SortDeterministicWithinPriority() {
        let ips: Set<String> = ["192.168.1.10", "192.168.1.2", "10.0.0.5", "8.8.8.8"]
        let prioritized = IPHeuristics.prioritizedIPv4(ips)
        // Highest priority private blocks first (192.168.*, then 10.*), then public.
        // Within same priority, numeric ordering ascending by octets.
        #expect(prioritized.first == "192.168.1.2")
        #expect(prioritized[1] == "192.168.1.10")
        // Ensure 10.* appears before 8.8.8.8 (public)
        #expect(prioritized.contains("10.0.0.5"))
        if let idx10 = prioritized.firstIndex(of: "10.0.0.5"), let idx8 = prioritized.firstIndex(of: "8.8.8.8") {
            #expect(idx10 < idx8)
        }
    }

    @Test func testBestDisplayIPPrefersPrivateOverPublicOverLinkLocalOverLocalhost() {
        let ips: Set<String> = ["127.0.0.1", "8.8.8.8", "169.254.1.1", "192.168.0.5"]
        #expect(IPHeuristics.bestDisplayIP(ips) == "192.168.0.5")
    }
}
