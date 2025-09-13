// filepath: BonjourScannerTests/ARPServiceAsyncTests.swift
@preconcurrency import Testing
@testable import BonjourScanner

struct ARPServiceAsyncTests {
    @MainActor
    @Test func testCalculateSubnetIPsAsync() async throws {
        let svc = ARPService()
        let ips = try await svc.calculateSubnetIPsAsync(from: "192.168.1.42")
        #expect(ips.contains("192.168.1.1"))
        #expect(!ips.contains("192.168.1.42")) // excludes self
        #expect(ips.count == 253) // 1..254 excluding .42
    }

    @MainActor
    @Test func testGetMACAsyncRejectsIPv6() async {
        let svc = ARPService()
        do {
            _ = try await svc.getMACAsync(for: "::1")
            #expect(false) // should not reach
        } catch BonjourScannerError.macLookupFailed(let ip) {
            #expect(ip == "::1")
        } catch {
            #expect(false)
        }
    }
}
