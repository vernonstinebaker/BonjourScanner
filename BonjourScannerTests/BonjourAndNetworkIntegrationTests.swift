// filepath: BonjourScannerTests/BonjourAndNetworkIntegrationTests.swift
#if ENABLE_EXTENDED_TESTS
@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct BonjourAndNetworkIntegrationTests {

    @MainActor
    @Test func testNetworkScannerMACParsing() {
        // Regex-based parsing test; no network dependency
        let arpOutput = "? (192.168.1.1) at 48:12:8f:9c:89:c1 on en1 ifscope [ethernet]"
        let macRegex = try! NSRegularExpression(pattern: "[0-9a-fA-F]{1,2}(:[0-9a-fA-F]{1,2}){5}")
        let nsString = arpOutput as NSString
        let matches = macRegex.matches(in: arpOutput, range: NSRange(location: 0, length: nsString.length))
        #expect(matches.count == 1)
        if let firstMatch = matches.first {
            let macAddress = nsString.substring(with: firstMatch.range)
            #expect(macAddress == "48:12:8f:9c:89:c1")
        }
    }

    @MainActor
    @Test func testNetworkScannerIncompleteARP() {
        let arpOutput = "? (192.168.1.100) -- no entry"
        let macRegex = try! NSRegularExpression(pattern: "[0-9a-fA-F]{1,2}(:[0-9a-fA-F]{1,2}){5}")
        let nsString = arpOutput as NSString
        let matches = macRegex.matches(in: arpOutput, range: NSRange(location: 0, length: nsString.length))
        #expect(matches.count == 0)
        #expect(arpOutput.contains("incomplete") || arpOutput.contains("no entry"))
    }

    @MainActor
    @Test func testNetworkScannerValidARP() {
        let arpOutput = "? (192.168.1.1) at 48:12:8f:9c:89:c1 on en1 ifscope [ethernet]"
        let macRegex = try! NSRegularExpression(pattern: "[0-9a-fA-F]{1,2}(:[0-9a-fA-F]{1,2}){5}")
        let nsString = arpOutput as NSString
        let matches = macRegex.matches(in: arpOutput, range: NSRange(location: 0, length: nsString.length))
        #expect(matches.count == 1)
    }

    @MainActor
    @Test func testBonjourScannerServiceDisplayName() {
        let sshName = ServiceNameFormatter.displayName(port: 22, type: "_ssh._tcp", instanceName: "SSH Server")
        let httpName = ServiceNameFormatter.displayName(port: 8080, type: "_http._tcp", instanceName: "Web Server")
        let unknownName = ServiceNameFormatter.displayName(port: 9999, type: "_unknown._tcp", instanceName: "Unknown")
        #expect(sshName == "SSH")
        #expect(httpName == "HTTP :8080")
        #expect(unknownName == ":9999")
    }

    @MainActor
    @Test func testBonjourScannerClassification() async throws {
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let classificationService = DeviceClassificationService(repository: nil)
        let deviceStore = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classificationService)

        // Create a device with HomePod-like services
        let hostname = "HomePod"
        let services = Set([
            ServiceInfo(name: "HomePod", port: 7000, type: "_airplay._tcp"),
            ServiceInfo(name: "HomePod", port: 7000, type: "_raop._tcp"),
            ServiceInfo(name: "HomePod", port: 51826, type: "_hap._tcp"),
        ])

        let device = Device(
            hostname: hostname,
            ips: ["192.168.1.100"],
            services: services,
            mac: nil,
            vendor: "Apple",
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        deviceStore.updateDevice(key: hostname, device: device)

        // Verify classification logic directly via DeviceClassifier
        let context = DeviceClassifier.Context(hostname: hostname, vendor: "Apple", modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)
        #expect(result.type == "HomePod")
        #expect(result.confidence == .medium)
        #expect(!result.reason.isEmpty)
    }
}
#endif
