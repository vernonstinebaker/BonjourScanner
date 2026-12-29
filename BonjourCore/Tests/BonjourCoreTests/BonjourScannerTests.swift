//
//  BonjourScannerTests.swift
//  BonjourScannerTests
//
//  Created by Vernon Stinebaker on 9/9/25.
//

import Testing
@testable import BonjourCore
import Foundation

struct BonjourScannerTests {

    // MARK: - ServiceNameFormatter Tests

    @MainActor
    @Test func testServiceNameFormatterStandardPorts() {
        // Test standard ports return service name without port
        #expect(ServiceNameFormatter.displayName(port: 80, type: "_http._tcp", instanceName: "Web Server") == "HTTP")
        #expect(ServiceNameFormatter.displayName(port: 443, type: "_https._tcp", instanceName: "Secure Server") == "HTTPS")
        #expect(ServiceNameFormatter.displayName(port: 22, type: "_ssh._tcp", instanceName: "SSH Server") == "SSH")
        #expect(ServiceNameFormatter.displayName(port: 21, type: "_ftp._tcp", instanceName: "FTP Server") == "FTP")
        #expect(ServiceNameFormatter.displayName(port: 445, type: "_smb._tcp", instanceName: "SMB Server") == "SMB")
        #expect(ServiceNameFormatter.displayName(port: 548, type: "_afp._tcp", instanceName: "AFP Server") == "AFP")
        #expect(ServiceNameFormatter.displayName(port: 631, type: "_ipp._tcp", instanceName: "Printer") == "IPP")
        #expect(ServiceNameFormatter.displayName(port: 23, type: "_telnet._tcp", instanceName: "Telnet Server") == "Telnet")
        #expect(ServiceNameFormatter.displayName(port: 53, type: "_dns._udp", instanceName: "DNS Server") == "DNS")
    }

    @MainActor
    @Test func testServiceNameFormatterAlternatePorts() {
        // Test alternate ports include port number
        #expect(ServiceNameFormatter.displayName(port: 8080, type: "_http._tcp", instanceName: "Web Server") == "HTTP :8080")
        #expect(ServiceNameFormatter.displayName(port: 8443, type: "_https._tcp", instanceName: "Secure Server") == "HTTPS :8443")
        #expect(ServiceNameFormatter.displayName(port: 2222, type: "_ssh._tcp", instanceName: "SSH Server") == "SSH :2222")
        #expect(ServiceNameFormatter.displayName(port: 2121, type: "_ftp._tcp", instanceName: "FTP Server") == "FTP :2121")
        #expect(ServiceNameFormatter.displayName(port: 139, type: "_smb._tcp", instanceName: "SMB Server") == "SMB :139")
        #expect(ServiceNameFormatter.displayName(port: 1548, type: "_afp._tcp", instanceName: "AFP Server") == "AFP :1548")
        #expect(ServiceNameFormatter.displayName(port: 8631, type: "_ipp._tcp", instanceName: "Printer") == "IPP :8631")
        #expect(ServiceNameFormatter.displayName(port: 8023, type: "_telnet._tcp", instanceName: "Telnet Server") == "Telnet :8023")
    }

    @MainActor
    @Test func testServiceNameFormatterSpecialServices() {
        // Test services without standard ports
        #expect(ServiceNameFormatter.displayName(port: 7000, type: "_airplay._tcp", instanceName: "AirPlay") == "AirPlay")
        #expect(ServiceNameFormatter.displayName(port: 7000, type: "_raop._tcp", instanceName: "AirPlay Audio") == "AirPlay Audio")
        #expect(ServiceNameFormatter.displayName(port: 51826, type: "_hap._tcp", instanceName: "HomeKit") == "HomeKit")
        #expect(ServiceNameFormatter.displayName(port: 80, type: "_printer._tcp", instanceName: "Printer") == "Printer")
        #expect(ServiceNameFormatter.displayName(port: 80, type: "_scanner._tcp", instanceName: "Scanner") == "Scanner")
        #expect(ServiceNameFormatter.displayName(port: 80, type: "_googlecast._tcp", instanceName: "Chromecast") == "Chromecast")
        #expect(ServiceNameFormatter.displayName(port: 80, type: "_spotify-connect._tcp", instanceName: "Spotify") == "Spotify")
        #expect(ServiceNameFormatter.displayName(port: 80, type: "_sonos._tcp", instanceName: "Sonos") == "Sonos")
        #expect(ServiceNameFormatter.displayName(port: 49152, type: "_mediaremotetv._tcp.", instanceName: "Remote") == "Media Remote")
        #expect(ServiceNameFormatter.displayName(port: 445, type: "_adisk._tcp.", instanceName: "Time Machine") == "Time Machine")
    }

    @MainActor
    @Test func testServiceNameFormatterFallback() {
        // Test unknown services fall back to port-only format
        #expect(ServiceNameFormatter.displayName(port: 9999, type: "_unknown._tcp", instanceName: "Unknown") == ":9999")
        #expect(ServiceNameFormatter.displayName(port: 9998, type: "_custom._tcp", instanceName: "Custom") == ":9998")
    }

    @MainActor
    @Test func testServiceNameFormatterPortLookup() {
        // Test well-known ports from lookup table
        #expect(ServiceNameFormatter.displayName(port: 993, type: "_custom._tcp", instanceName: "IMAPS") == "IMAPS")
        #expect(ServiceNameFormatter.displayName(port: 995, type: "_custom._tcp", instanceName: "POP3S") == "POP3S")
        #expect(ServiceNameFormatter.displayName(port: 5000, type: "_custom._tcp", instanceName: "UPnP") == "UPnP")
        #expect(ServiceNameFormatter.displayName(port: 5353, type: "_custom._tcp", instanceName: "mDNS") == "mDNS")
    }

    // MARK: - DeviceClassifier Tests (Phase 1 scope)

    @MainActor
    @Test func testDeviceClassifierHomePod() {
        let services = Set([
            ServiceInfo(name: "HomePod", port: 7000, type: "_airplay._tcp"),
            ServiceInfo(name: "HomePod", port: 7000, type: "_raop._tcp"),
            ServiceInfo(name: "HomePod", port: 51826, type: "_hap._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "HomePod", vendor: "Apple", modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "HomePod")
        #expect(result.confidence == .medium)
        // Reason string format is implementation detail; ensure it's non-empty
        #expect(!result.reason.isEmpty)
    }

    @MainActor
    @Test func testDeviceClassifierAppleTV() {
        let services = Set([
            ServiceInfo(name: "AppleTV", port: 7000, type: "_airplay._tcp"),
            ServiceInfo(name: "AppleTV", port: 49153, type: "_mediaremotetv._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "AppleTV", vendor: "Apple", modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Apple TV")
        #expect(result.confidence == .high || result.confidence == .medium)
        #expect(!result.reason.isEmpty)
    }

    @MainActor
    @Test func testDeviceClassifierAppleTVWithASQUIC() {
        let services = Set([
            ServiceInfo(name: "AppleTV", port: 80, type: "_asquic._udp"),
            ServiceInfo(name: "AppleTV", port: 7000, type: "_airplay._tcp"),
            ServiceInfo(name: "AppleTV", port: 7000, type: "_raop._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "AppleTV", vendor: "Apple", modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Apple TV")
        #expect(result.confidence == .medium)
    }

    @MainActor
    @Test func testDeviceClassifierHomePodWithASQUIC() {
        let services = Set([
            ServiceInfo(name: "HomePod", port: 80, type: "_asquic._udp"),
            ServiceInfo(name: "HomePod", port: 7000, type: "_airplay._tcp"),
            ServiceInfo(name: "HomePod", port: 7000, type: "_raop._tcp"),
            ServiceInfo(name: "HomePod", port: 51826, type: "_hap._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "HomePod", vendor: "Apple", modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "HomePod")
        #expect(result.confidence == .medium)
    }

    @MainActor
    @Test func testDeviceClassifierMacByHostname() {
        let services = Set([
            ServiceInfo(name: "MacBook", port: 22, type: "_ssh._tcp"),
            ServiceInfo(name: "MacBook", port: 445, type: "_smb._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "MacBook Pro", vendor: "Apple", modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "MacBook Pro")
        #expect(result.confidence == .high)
    }

    @MainActor
    @Test func testDeviceClassifierPrinter() {
        let services = Set([
            ServiceInfo(name: "Printer", port: 631, type: "_ipp._tcp"),
            ServiceInfo(name: "Printer", port: 80, type: "_printer._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "Printer.local", vendor: nil, modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Network Printer")
        #expect(result.confidence == .medium)
    }

    @MainActor
    @Test func testDeviceClassifierXiaomiParsing() {
        let services = Set([
            ServiceInfo(name: "Xiaomi", port: 54321, type: "_miio._udp")
        ])
        let ctx1 = DeviceClassifier.Context(hostname: "zhimi-airpurifier-m1_miio.local", vendor: nil, modelHint: nil, services: services)
        #expect(DeviceClassifier.classify(ctx1).type == "Air Purifier")

        let ctx2 = DeviceClassifier.Context(hostname: "xiaomi-repeater-v3_miio.local", vendor: nil, modelHint: nil, services: services)
        #expect(DeviceClassifier.classify(ctx2).type == "Network Repeater")

        let ctx3 = DeviceClassifier.Context(hostname: "xiaomi-device.local", vendor: nil, modelHint: nil, services: services)
        #expect(DeviceClassifier.classify(ctx3).type == "Xiaomi Device")
    }

    @MainActor
    @Test func testDeviceClassifierUnknown() {
        let services = Set([
            ServiceInfo(name: "Unknown", port: 9999, type: "_unknown._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "Unknown.local", vendor: nil, modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == nil)
        #expect(result.confidence == .unknown)
    }

    // Disable all remaining legacy and integration tests for Phase 1

    // MARK: - Model & Repository Tests (Phase 1)

    @MainActor
    @Test func testDeviceCodableRoundTrip() throws {
        let services = Set([
            ServiceInfo(name: "TestHTTP", port: 80, type: "_http._tcp"),
            ServiceInfo(name: "TestSSH", port: 22, type: "_ssh._tcp")
        ])
        let device = Device(
            hostname: "example.local",
            ips: ["192.168.1.50", "127.0.0.1"],
            services: services,
            mac: "00:11:22:33:44:55",
            vendor: "Acme",
            deviceType: "TestDevice",
            modelHint: "hint",
            deviceTypeConfidence: .medium,
            classificationReason: "unit test",
            firstSeen: Date(timeIntervalSince1970: 1_700_000_000),
            lastSeen: Date(timeIntervalSince1970: 1_700_000_100),
            discoveryMethod: .bonjour
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(device)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(Device.self, from: data)

        #expect(decoded == device)
        #expect(decoded.bestDisplayIP == "192.168.1.50")
    }

    @MainActor
    @Test func testDeviceRepositoryCRUD() async throws {
        let repo = DeviceRepository.Repository()
        let key = "example.local"
        let device = Device(
            hostname: key,
            ips: ["192.168.1.51"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(timeIntervalSince1970: 1_700_000_000),
            lastSeen: Date(timeIntervalSince1970: 1_700_000_100),
            discoveryMethod: .bonjour
        )

        await repo.updateDevice(key: key, device: device)
        #expect(await repo.contains(key: key) == true)
        #expect((await repo.getDevice(key: key))?.hostname == key)

        let found = await repo.findDeviceByIP("192.168.1.51")
        #expect(found?.key == key)

        var updated = device
        updated.mac = "de:ad:be:ef:00:01"
        await repo.updateDevice(key: key, device: updated)
        #expect((await repo.getDevice(key: key))?.mac == "de:ad:be:ef:00:01")

        await repo.removeDevice(key: key)
        #expect(await repo.contains(key: key) == false)
    }

    // MARK: - BonjourScanner Tests (disabled while refactoring)

    // (Moved integration and extended tests to separate files under conditional compilation flags.)

    @Test func example() async throws {
        // This is the original example test - keeping for compatibility
        #expect(2 + 2 == 4)
    }
}
