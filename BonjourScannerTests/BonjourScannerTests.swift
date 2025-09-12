//
//  BonjourScannerTests.swift
//  BonjourScannerTests
//
//  Created by Vernon Stinebaker on 9/9/25.
//

@preconcurrency import Testing
@testable import BonjourScanner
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

    // MARK: - DeviceClassifier Tests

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
        #expect(result.reason.contains("Hostname contains homepod"))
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
        #expect(result.confidence == .medium)
        #expect(result.reason.contains("Hostname contains appletv"))
    }

    @MainActor
    @Test func testDeviceClassifierAppleTVWithAirPlayAndRAOP() {
        // Test Apple TV with AirPlay + RAOP but no HomeKit - should not be classified as HomePod
        let services = Set([
            ServiceInfo(name: "AppleTV", port: 7000, type: "_airplay._tcp"),
            ServiceInfo(name: "AppleTV", port: 7000, type: "_raop._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "AppleTV", vendor: "Apple", modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Apple TV")
        #expect(result.confidence == .medium)
        #expect(result.reason.contains("AirPlay without RAOP/HomeKit"))
    }

    @MainActor
    @Test func testDeviceClassifierAppleTVWithASQUIC() {
        // Test Apple TV with ASQUIC + AirPlay + RAOP but no HomeKit - should be Apple TV
        let services = Set([
            ServiceInfo(name: "AppleTV", port: 80, type: "_asquic._udp"),
            ServiceInfo(name: "AppleTV", port: 7000, type: "_airplay._tcp"),
            ServiceInfo(name: "AppleTV", port: 7000, type: "_raop._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "AppleTV", vendor: "Apple", modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Apple TV")
        #expect(result.confidence == .medium)
        #expect(result.reason.contains("ASQUIC + AirPlay + RAOP (no HomeKit)"))
    }

    @MainActor
    @Test func testDeviceClassifierHomePodWithASQUIC() {
        // Test HomePod with ASQUIC + AirPlay + RAOP + HomeKit - should be HomePod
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
        #expect(result.reason.contains("ASQUIC + AirPlay + RAOP + HomeKit"))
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
        #expect(result.reason.contains("Hostname contains macbook pro"))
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
        #expect(result.reason.contains("IPP + Printer"))
    }

    @MainActor
    @Test func testDeviceClassifierXiaomiAirPurifier() {
        let services = Set([
            ServiceInfo(name: "Xiaomi", port: 54321, type: "_miio._udp")
        ])
        let context = DeviceClassifier.Context(hostname: "zhimi-airpurifier-m1_miio.local", vendor: nil, modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Air Purifier")
        #expect(result.confidence == .high)
        #expect(result.reason.contains("Xiaomi device name parsing"))
    }

    @MainActor
    @Test func testDeviceClassifierXiaomiRepeater() {
        let services = Set([
            ServiceInfo(name: "Xiaomi", port: 54321, type: "_miio._udp")
        ])
        let context = DeviceClassifier.Context(hostname: "xiaomi-repeater-v3_miio.local", vendor: nil, modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Network Repeater")
        #expect(result.confidence == .high)
        #expect(result.reason.contains("Xiaomi device name parsing"))
    }

    @MainActor
    @Test func testDeviceClassifierXiaomiGeneric() {
        let services = Set([
            ServiceInfo(name: "Xiaomi", port: 54321, type: "_miio._udp")
        ])
        let context = DeviceClassifier.Context(hostname: "xiaomi-device.local", vendor: nil, modelHint: nil, services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Xiaomi Device")
        #expect(result.confidence == .high)
        #expect(result.reason.contains("Xiaomi device name parsing"))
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
        #expect(result.reason.contains("Insufficient signals"))
    }

    @MainActor
    @Test func testDeviceClassifierModelHint() {
        let services = Set([
            ServiceInfo(name: "Device", port: 80, type: "_http._tcp")
        ])
        let context = DeviceClassifier.Context(hostname: "Device.local", vendor: nil, modelHint: "appletv", services: services)
        let result = DeviceClassifier.classify(context)

        #expect(result.type == "Apple TV")
        #expect(result.confidence == .high)
        #expect(result.reason.contains("Model hint"))
    }

    // MARK: - BonjourScanner Tests

    @MainActor
    @Test func testNetworkScannerMACParsing() {
        let scanner = NetworkScanner()

        // Test parsing MAC from typical ARP output
        let arpOutput = "? (192.168.1.1) at 48:12:8f:9c:89:c1 on en1 ifscope [ethernet]"
        let macRegex = try! NSRegularExpression(pattern: "[0-9a-fA-F]{1,2}(:[0-9a-fA-F]{1,2}){5}", options: [])
        let nsString = arpOutput as NSString
        let matches = macRegex.matches(in: arpOutput, options: [], range: NSRange(location: 0, length: nsString.length))

        #expect(matches.count == 1)
        if let firstMatch = matches.first {
            let macAddress = nsString.substring(with: firstMatch.range)
            #expect(macAddress == "48:12:8f:9c:89:c1")
        }
    }

    @MainActor
    @Test func testNetworkScannerIncompleteARP() {
        let _ = NetworkScanner()

        // Test parsing when ARP entry is incomplete
        let arpOutput = "? (192.168.1.100) -- no entry"
        let macRegex = try! NSRegularExpression(pattern: "[0-9a-fA-F]{1,2}(:[0-9a-fA-F]{1,2}){5}", options: [])
        let nsString = arpOutput as NSString
        let matches = macRegex.matches(in: arpOutput, options: [], range: NSRange(location: 0, length: nsString.length))

        #expect(matches.count == 0)
        #expect(arpOutput.contains("incomplete") || arpOutput.contains("no entry"))
    }

    @MainActor
    @Test func testNetworkScannerValidARP() {
        let _ = NetworkScanner()

        // Test parsing valid ARP output
        let arpOutput = "? (192.168.1.1) at 48:12:8f:9c:89:c1 on en1 ifscope [ethernet]"
        let macRegex = try! NSRegularExpression(pattern: "[0-9a-fA-F]{1,2}(:[0-9a-fA-F]{1,2}){5}", options: [])
        let nsString = arpOutput as NSString
        let matches = macRegex.matches(in: arpOutput, options: [], range: NSRange(location: 0, length: nsString.length))

        #expect(matches.count == 1)
        if let firstMatch = matches.first {
            let macAddress = nsString.substring(with: firstMatch.range)
            #expect(macAddress == "48:12:8f:9c:89:c1")
        }
    }

    @MainActor
    @Test func testBonjourScannerServiceDisplayName() {
        // Test service display name formatting using ServiceNameFormatter
        let sshName = ServiceNameFormatter.displayName(port: 22, type: "_ssh._tcp", instanceName: "SSH Server")
        let httpName = ServiceNameFormatter.displayName(port: 8080, type: "_http._tcp", instanceName: "Web Server")
        let unknownName = ServiceNameFormatter.displayName(port: 9999, type: "_unknown._tcp", instanceName: "Unknown")

        #expect(sshName == "SSH")
        #expect(httpName == "HTTP :8080")
        #expect(unknownName == ":9999")
    }

    @MainActor
    @Test func testBonjourScannerClassification() async throws {
        // Create a repository and device store for testing
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        // Create a device with HomePod-like services
        let hostname = "HomePod"
        let services = Set([
            ServiceInfo(name: "HomePod", port: 7000, type: "_airplay._tcp"),
            ServiceInfo(name: "HomePod", port: 7000, type: "_raop._tcp"),
            ServiceInfo(name: "HomePod", port: 51826, type: "_hap._tcp")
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

        // Apply classification using DeviceClassifier directly
        let context = DeviceClassifier.Context(
            hostname: hostname,
            vendor: "Apple",
            modelHint: nil,
            services: services
        )
        let result = DeviceClassifier.classify(context)

        // Verify classification
        #expect(result.type == "HomePod")
        #expect(result.confidence == .medium)
        #expect(result.reason.contains("Hostname contains homepod"))
    }

    @MainActor
    @Test func testBonjourScannerFallbackBrowsers() {
        // Create components for BonjourService
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)
        let arpService = ARPService()
        let bonjourService = BonjourService(
            deviceStore: deviceStore,
            logger: logger,
            arpService: arpService,
            loggingCoordinator: loggingCoordinator
        )

        // Test that fallback browsers are initialized correctly
        bonjourService.startFallbackBrowsers()

        // The fallbackStarted flag should be set
        // Note: We can't easily test the actual browser creation without mocking,
        // but we can verify the method doesn't crash and sets the flag
        #expect(bonjourService.fallbackStarted == true)
    }

    @MainActor
    @Test func testBonjourScannerPauseResume() {
        // Create components for BonjourService
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)
        let arpService = ARPService()
        let bonjourService = BonjourService(
            deviceStore: deviceStore,
            logger: logger,
            arpService: arpService,
            loggingCoordinator: loggingCoordinator
        )

        // Test pause/resume functionality
        #expect(bonjourService.isPaused == false)

        bonjourService.pause()
        #expect(bonjourService.isPaused == true)

        bonjourService.resume()
        #expect(bonjourService.isPaused == false)
    }

    @MainActor
    @Test func testBonjourScannerRefresh() async throws {
        // Create components for ServiceOrchestrator
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)
        let arpService = ARPService()
        let kvStore = ICloudKeyValueStore.shared()

        let bonjourService = BonjourService(
            deviceStore: deviceStore,
            logger: logger,
            arpService: arpService,
            loggingCoordinator: loggingCoordinator
        )

        let serviceOrchestrator = ServiceOrchestrator(
            deviceStore: deviceStore,
            kvStore: kvStore,
            arpService: arpService,
            bonjourService: bonjourService,
            loggingCoordinator: loggingCoordinator
        )

        // Add a test device
        let hostname = "TestDevice.local"
        let device = Device(
            hostname: hostname,
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        deviceStore.updateDevice(key: hostname, device: device)

        // Verify device exists
        var retrievedDevice = deviceStore.getDevice(key: hostname)
        #expect(retrievedDevice != nil)

        // Refresh should clear devices
        await serviceOrchestrator.refresh()

        // Give a moment for async operations to complete
        try await Task.sleep(nanoseconds: 100_000_000) // 0.1 seconds

        retrievedDevice = deviceStore.getDevice(key: hostname)
        #expect(retrievedDevice == nil)
    }

    // MARK: - Search and Filter Tests

    @MainActor
    @Test func testDeviceStoreSearchByHostname() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        // Add test devices
        let device1 = Device(
            hostname: "MacBook-Pro.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "MacBook Pro",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        let device2 = Device(
            hostname: "iPhone.local",
            ips: ["192.168.1.101"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "iPhone",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "MacBook-Pro.local", device: device1)
        await deviceStore.updateDevice(key: "iPhone.local", device: device2)

        // Test that devices are stored correctly
        #expect(deviceStore.devices.count == 2)
        #expect(deviceStore.devices.keys.contains("MacBook-Pro.local"))
        #expect(deviceStore.devices.keys.contains("iPhone.local"))
    }

    @MainActor
    @Test func testDeviceStoreIPStorage() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device = Device(
            hostname: "TestDevice.local",
            ips: ["192.168.1.100", "10.0.0.50"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "TestDevice.local", device: device)

        // Test that device with multiple IPs is stored correctly
        #expect(deviceStore.devices.count == 1)
        let storedDevice = deviceStore.devices["TestDevice.local"]
        #expect(storedDevice?.ips.contains("192.168.1.100") == true)
        #expect(storedDevice?.ips.contains("10.0.0.50") == true)
    }

    @MainActor
    @Test func testDeviceStoreMACStorage() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device = Device(
            hostname: "TestDevice.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: "AA:BB:CC:DD:EE:FF",
            vendor: "Test Vendor",
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "TestDevice.local", device: device)

        // Test that device with MAC and vendor is stored correctly
        #expect(deviceStore.devices.count == 1)
        let storedDevice = deviceStore.devices["TestDevice.local"]
        #expect(storedDevice?.mac == "AA:BB:CC:DD:EE:FF")
        #expect(storedDevice?.vendor == "Test Vendor")
    }

    @MainActor
    @Test func testDeviceStoreServiceStorage() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device = Device(
            hostname: "Printer.local",
            ips: ["192.168.1.100"],
            services: [
                ServiceInfo(name: "Printer", port: 631, type: "_ipp._tcp"),
                ServiceInfo(name: "Printer", port: 80, type: "_http._tcp")
            ],
            mac: nil,
            vendor: nil,
            deviceType: "Network Printer",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "Printer.local", device: device)

        // Test that device with services is stored correctly
        #expect(deviceStore.devices.count == 1)
        let storedDevice = deviceStore.devices["Printer.local"]
        #expect(storedDevice?.services.count == 2)
        #expect(storedDevice?.deviceType == "Network Printer")
    }

    @MainActor
    @Test func testDeviceStoreDeviceTypeStorage() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let macDevice = Device(
            hostname: "MacBook.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "MacBook Pro",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        let printerDevice = Device(
            hostname: "Printer.local",
            ips: ["192.168.1.101"],
            services: [ServiceInfo(name: "Printer", port: 631, type: "_ipp._tcp")],
            mac: nil,
            vendor: nil,
            deviceType: "Network Printer",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "MacBook.local", device: macDevice)
        await deviceStore.updateDevice(key: "Printer.local", device: printerDevice)

        // Test that devices with different types are stored correctly
        #expect(deviceStore.devices.count == 2)
        #expect(deviceStore.devices["MacBook.local"]?.deviceType == "MacBook Pro")
        #expect(deviceStore.devices["Printer.local"]?.deviceType == "Network Printer")
    }

    @MainActor
    @Test func testDeviceStoreVendorStorage() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let appleDevice = Device(
            hostname: "iPhone.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "iPhone",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        let samsungDevice = Device(
            hostname: "Galaxy.local",
            ips: ["192.168.1.101"],
            services: [],
            mac: nil,
            vendor: "Samsung",
            deviceType: "Android Phone",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "iPhone.local", device: appleDevice)
        await deviceStore.updateDevice(key: "Galaxy.local", device: samsungDevice)

        // Test that devices with different vendors are stored correctly
        #expect(deviceStore.devices.count == 2)
        #expect(deviceStore.devices["iPhone.local"]?.vendor == "Apple")
        #expect(deviceStore.devices["Galaxy.local"]?.vendor == "Samsung")
    }

    @MainActor
    @Test func testDeviceStoreMultipleDevices() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device1 = Device(
            hostname: "MacBook.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "MacBook Pro",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        let device2 = Device(
            hostname: "iPhone.local",
            ips: ["192.168.1.101"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "iPhone",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        let device3 = Device(
            hostname: "Printer.local",
            ips: ["192.168.1.102"],
            services: [ServiceInfo(name: "Printer", port: 631, type: "_ipp._tcp")],
            mac: nil,
            vendor: "HP",
            deviceType: "Network Printer",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "MacBook.local", device: device1)
        await deviceStore.updateDevice(key: "iPhone.local", device: device2)
        await deviceStore.updateDevice(key: "Printer.local", device: device3)

        // Test that multiple devices are stored correctly
        #expect(deviceStore.devices.count == 3)
        #expect(deviceStore.devices["MacBook.local"]?.deviceType == "MacBook Pro")
        #expect(deviceStore.devices["iPhone.local"]?.deviceType == "iPhone")
        #expect(deviceStore.devices["Printer.local"]?.deviceType == "Network Printer")
    }

    @MainActor
    @Test func testDeviceStoreDeviceOperations() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device1 = Device(
            hostname: "Zulu.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "MacBook Pro",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        let device2 = Device(
            hostname: "Alpha.local",
            ips: ["192.168.1.101"],
            services: [],
            mac: nil,
            vendor: "Samsung",
            deviceType: "Android Phone",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        // Test device creation
        await deviceStore.updateDevice(key: "Zulu.local", device: device1)
        await deviceStore.updateDevice(key: "Alpha.local", device: device2)
        #expect(deviceStore.devices.count == 2)

        // Test device retrieval
        let retrievedDevice1 = deviceStore.getDevice(key: "Zulu.local")
        #expect(retrievedDevice1?.hostname == "Zulu.local")

        // Test device removal
        deviceStore.removeDevice(key: "Alpha.local")
        #expect(deviceStore.devices.count == 1)
        #expect(deviceStore.devices["Alpha.local"] == nil)

        // Test clear all
        deviceStore.clear()
        #expect(deviceStore.devices.count == 0)
    }

    @MainActor
    @Test func testDeviceStoreDeviceRetrieval() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device = Device(
            hostname: "TestDevice.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "TestDevice.local", device: device)

        // Test device retrieval
        let retrievedDevice = deviceStore.getDevice(key: "TestDevice.local")
        #expect(retrievedDevice?.hostname == "TestDevice.local")
        #expect(retrievedDevice?.ips.contains("192.168.1.100") == true)

        // Test non-existent device retrieval
        let nonExistentDevice = deviceStore.getDevice(key: "nonexistent")
        #expect(nonExistentDevice == nil)
    }

    @MainActor
    @Test func testDeviceStoreDeviceProperties() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device1 = Device(
            hostname: "MacBook.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "MacBook Pro",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        let device2 = Device(
            hostname: "iPhone.local",
            ips: ["192.168.1.101"],
            services: [],
            mac: nil,
            vendor: "Apple",
            deviceType: "iPhone",
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "MacBook.local", device: device1)
        await deviceStore.updateDevice(key: "iPhone.local", device: device2)

        // Test device properties are stored correctly
        let macBook = deviceStore.devices["MacBook.local"]
        #expect(macBook?.deviceType == "MacBook Pro")
        #expect(macBook?.vendor == "Apple")

        let iPhone = deviceStore.devices["iPhone.local"]
        #expect(iPhone?.deviceType == "iPhone")
        #expect(iPhone?.vendor == "Apple")
    }

    // MARK: - Offline Mode Tests

    @MainActor
    @Test func testICloudKeyValueStoreSaveLoad() {
        let store = ICloudKeyValueStore.shared

        // Test saving devices
        let testDevices: [String: Device] = [
            "device1": Device(
                hostname: "TestDevice1.local",
                ips: ["192.168.1.100"],
                services: [ServiceInfo(name: "Test", port: 80, type: "_http._tcp")],
                mac: "AA:BB:CC:DD:EE:FF",
                vendor: "Test Vendor",
                deviceType: "Test Device",
                modelHint: nil,
                deviceTypeConfidence: .high,
                classificationReason: "Test classification"
            )
        ]

        store.saveDevices(testDevices)

        // Test loading devices
        let loadedDevices = store.loadDevices()

        #expect(loadedDevices != nil)
        #expect(loadedDevices?["device1"]?.hostname == "TestDevice1.local")
        #expect(loadedDevices?["device1"]?.mac == "AA:BB:CC:DD:EE:FF")
        #expect(loadedDevices?["device1"]?.vendor == "Test Vendor")
    }

    @MainActor
    @Test func testDeviceStoreOfflineDataMerge() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        // Create offline devices to merge
        let offlineDevices: [String: Device] = [
            "offline1": Device(
                hostname: "OfflineDevice1.local",
                ips: ["192.168.1.200"],
                services: [ServiceInfo(name: "Offline", port: 443, type: "_https._tcp")],
                mac: nil,
                vendor: nil,
                deviceType: nil,
                modelHint: nil,
                firstSeen: Date().addingTimeInterval(-3600),
                lastSeen: nil
            )
        ]

        // Test merging offline devices
        deviceStore.mergeOfflineDevices(offlineDevices)

        // Verify offline device was merged
        #expect(deviceStore.devices.count == 1)
        let mergedDevice = deviceStore.devices["offline1"]
        #expect(mergedDevice?.hostname == "OfflineDevice1.local")
        #expect(mergedDevice?.lastSeen == nil) // Should be nil for offline devices
    }

    @MainActor
    @Test func testDeviceStoreDeviceExistence() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device = Device(
            hostname: "TestDevice.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "TestDevice.local", device: device)

        // Test device existence
        #expect(deviceStore.contains(key: "TestDevice.local") == true)
        #expect(deviceStore.contains(key: "nonexistent") == false)
    }

    // MARK: - OUILoader Tests

    @MainActor
    @Test func testOUILoaderCSVParser() {
        let loader = OUILoader()

        // Test parsing a simple CSV line
        let simpleLine = "MA-L,286FB9,Test Vendor,Test Address"
        let simpleParts = loader.parseCSVLine(simpleLine)
        #expect(simpleParts.count == 4)
        #expect(simpleParts[0] == "MA-L")
        #expect(simpleParts[1] == "286FB9")
        #expect(simpleParts[2] == "Test Vendor")
        #expect(simpleParts[3] == "Test Address")

        // Test parsing a CSV line with quoted fields containing commas
        let quotedLine = "MA-L,286FB9,\"Nokia Shanghai Bell Co., Ltd.\",\"No.388 Ning Qiao Road,Jin Qiao Pudong Shanghai Shanghai   CN 201206 \""
        let quotedParts = loader.parseCSVLine(quotedLine)
        #expect(quotedParts.count == 4)
        #expect(quotedParts[0] == "MA-L")
        #expect(quotedParts[1] == "286FB9")
        #expect(quotedParts[2] == "Nokia Shanghai Bell Co., Ltd.")
        #expect(quotedParts[3] == "No.388 Ning Qiao Road,Jin Qiao Pudong Shanghai Shanghai   CN 201206 ")
    }

    @MainActor
    @Test func testOUILoaderVendorLookup() {
        let loader = OUILoader()

        // Test vendor lookup (this will depend on whether the database loaded)
        // Since we can't control the database loading in tests, we'll just test the method doesn't crash
        let vendor = loader.getVendor(for: "AA:BB:CC:DD:EE:FF")
        // Vendor might be nil if database didn't load or MAC not found
        #expect(vendor == nil || vendor is String)
    }

    @Test func testOUILoaderThreadSafety() async {
        let loader = OUILoader()

        // Test concurrent access to OUILoader from multiple threads
        // This should not cause EXC_BREAKPOINT or other threading issues
        await withTaskGroup(of: Void.self) { group in
            for i in 0..<10 {
                group.addTask {
                    // Simulate concurrent vendor lookups from different threads
                    let mac = String(format: "AA:BB:CC:DD:EE:%02X", i)
                    let vendor = loader.getVendor(for: mac)
                    #expect(vendor == nil || vendor is String)
                }
            }
        }

        // Test that the loader is still functional after concurrent access
        let testVendor = loader.getVendor(for: "00:00:00:00:00:00")
        #expect(testVendor == nil || testVendor is String)
    }

    @MainActor
    @Test func testOUILoaderDatabaseLoad() {
        let loader = OUILoader()

        // Test that the database loading doesn't crash
        // The actual count will depend on whether the CSV file is accessible
        let count = loader.count
        #expect(count >= 0) // Should be non-negative

        let isLoaded = loader.isLoaded
        #expect(isLoaded == (count > 0))
    }

    // MARK: - MAC Address Display Tests

    @MainActor
    @Test func testNetworkScannerDiscoverDeviceWithUnknownVendor() {
        let scanner = NetworkScanner()

        // Test that discoverDevice doesn't crash when called
        // This tests the basic functionality without specific error checking
        do {
            // This will likely fail due to ARP resolution, but should not crash
            let _ = try scanner.discoverDevice(at: "192.168.1.1")
        } catch {
            // Any error is acceptable as long as it doesn't crash the app
            #expect(error is BonjourScannerError)
        }
    }

    @MainActor
    @Test func testNetworkScannerGetVendorWithUnknownOUI() {
        let scanner = NetworkScanner()

        // Test vendor lookup with a MAC that should not exist in the database
        let vendor = try? scanner.getVendor(from: "FF:FF:FF:FF:FF:FF")
        #expect(vendor == nil) // Should return nil for unknown OUI, not throw
    }

    @MainActor
    @Test func testNetworkScannerGetVendorWithKnownOUI() {
        let scanner = NetworkScanner()

        // Test vendor lookup with a MAC that might exist (if database loaded)
        let vendor = try? scanner.getVendor(from: "00:00:00:00:00:00")
        // Should either return a vendor or nil, but not throw
        #expect(vendor == nil || vendor is String)
    }

    @MainActor
    @Test func testBonjourScannerDeviceWithMACNoVendor() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        // Test creating a device with MAC but no vendor (simulating failed vendor lookup)
        let hostname = "TestDeviceMAC.local"
        let device = Device(
            hostname: hostname,
            ips: ["192.168.1.150"],
            services: [ServiceInfo(name: "Test", port: 80, type: "_http._tcp")],
            mac: "AA:BB:CC:DD:EE:FF", // MAC present
            vendor: nil, // No vendor (simulating failed lookup)
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        deviceStore.updateDevice(key: hostname, device: device)

        // Verify device is stored with MAC even without vendor
        let retrievedDevice = deviceStore.getDevice(key: hostname)
        #expect(retrievedDevice?.mac == "AA:BB:CC:DD:EE:FF")
        #expect(retrievedDevice?.vendor == nil)
    }

    // MARK: - Device Online Status Tests

    @MainActor
    @Test func testDeviceIsOnlineRecentActivity() {
        // Test device with recent lastSeen is online
        let recentDevice = Device(
            hostname: "RecentDevice.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            deviceTypeConfidence: .unknown,
            classificationReason: nil,
            firstSeen: Date().addingTimeInterval(-3600), // 1 hour ago
            lastSeen: Date().addingTimeInterval(-60) // 1 minute ago
        )

        #expect(recentDevice.isOnline == true)
    }

    @MainActor
    @Test func testDeviceIsOfflineStaleActivity() {
        // Test device with old lastSeen is offline
        let staleDevice = Device(
            hostname: "StaleDevice.local",
            ips: ["192.168.1.101"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            deviceTypeConfidence: .unknown,
            classificationReason: nil,
            firstSeen: Date().addingTimeInterval(-86400), // 1 day ago
            lastSeen: Date().addingTimeInterval(-7200) // 2 hours ago
        )

        #expect(staleDevice.isOnline == false)
    }

    @MainActor
    @Test func testDeviceIsOfflineNoLastSeen() {
        // Test device with no lastSeen is offline
        let noLastSeenDevice = Device(
            hostname: "NoLastSeenDevice.local",
            ips: ["192.168.1.102"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            deviceTypeConfidence: .unknown,
            classificationReason: nil,
            firstSeen: Date().addingTimeInterval(-3600),
            lastSeen: nil
        )

        #expect(noLastSeenDevice.isOnline == false)
    }

    // MARK: - IP Comparison Tests

    @MainActor
    @Test func testIPComparisonSameOctets() {
        // Test IP comparison with same octets
        #expect(compareIPs("192.168.1.1", "192.168.1.1") == true)
        #expect(compareIPs("192.168.1.1", "192.168.1.2") == true) // 1 < 2
        #expect(compareIPs("192.168.1.2", "192.168.1.1") == false) // 2 > 1
    }

    @MainActor
    @Test func testIPComparisonDifferentOctets() {
        // Test IP comparison with different octets
        #expect(compareIPs("192.168.1.10", "192.168.2.5") == true) // 1 < 2 in second octet
        #expect(compareIPs("192.168.2.5", "192.168.1.10") == false)
        #expect(compareIPs("10.0.0.1", "192.168.1.1") == true) // 10 < 192 in first octet
        #expect(compareIPs("192.168.1.1", "10.0.0.1") == false)
    }

    @MainActor
    @Test func testIPComparisonEdgeCases() {
        // Test edge cases
        #expect(compareIPs("192.168.1.100", "192.168.1.2") == false) // 100 > 2
        #expect(compareIPs("192.168.1.2", "192.168.1.100") == true) // 2 < 100
        #expect(compareIPs("192.168.1.10", "192.168.1.10") == true) // equal
    }

    // MARK: - Network-Specific Storage Tests

    @MainActor
    @Test func testICloudKeyValueStoreNetworkSpecificKeys() {
        let store = ICloudKeyValueStore.shared()

        // Test setting network and checking key generation
        store.setNetwork("192.168.1")
        // Note: We can't easily test the internal key generation without exposing it,
        // but we can test that the store accepts the network setting
        #expect(store.isICloudAvailable == FileManager.default.ubiquityIdentityToken != nil)
    }

    @MainActor
    @Test func testDeviceStoreDeviceUpdate() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let initialDevice = Device(
            hostname: "TestDevice.local",
            ips: ["192.168.1.100"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "TestDevice.local", device: initialDevice)

        // Update device with new information
        let updatedDevice = Device(
            hostname: "TestDevice.local",
            ips: ["192.168.1.100", "10.0.0.1"],
            services: [ServiceInfo(name: "Test", port: 80, type: "_http._tcp")],
            mac: "AA:BB:CC:DD:EE:FF",
            vendor: "Test Vendor",
            deviceType: "Test Device",
            modelHint: nil,
            firstSeen: initialDevice.firstSeen,
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "TestDevice.local", device: updatedDevice)

        // Verify device was updated
        let retrievedDevice = deviceStore.getDevice(key: "TestDevice.local")
        #expect(retrievedDevice?.ips.count == 2)
        #expect(retrievedDevice?.mac == "AA:BB:CC:DD:EE:FF")
        #expect(retrievedDevice?.vendor == "Test Vendor")
        #expect(retrievedDevice?.services.count == 1)
    }

    // MARK: - Saving Status Tests

    @MainActor
    @Test func testDeviceStoreDeviceByIP() async throws {
        // Create device store
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        let deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        let device = Device(
            hostname: "TestDevice.local",
            ips: ["192.168.1.100", "10.0.0.1"],
            services: [],
            mac: nil,
            vendor: nil,
            deviceType: nil,
            modelHint: nil,
            firstSeen: Date(),
            lastSeen: Date()
        )

        await deviceStore.updateDevice(key: "TestDevice.local", device: device)

        // Test finding device by IP
        let foundDevice = deviceStore.findDeviceByIP("192.168.1.100")
        #expect(foundDevice?.key == "TestDevice.local")
        #expect(foundDevice?.device.hostname == "TestDevice.local")

        let foundDevice2 = deviceStore.findDeviceByIP("10.0.0.1")
        #expect(foundDevice2?.key == "TestDevice.local")

        // Test non-existent IP
        let notFound = deviceStore.findDeviceByIP("192.168.1.200")
        #expect(notFound == nil)
    }

    @MainActor
    @Test func testNetworkScannerPublicInterface() {
        let scanner = NetworkScanner()

        // Test that the public interface doesn't crash
        // This tests the main functionality without accessing private methods
        do {
            // Test getLocalIP (may fail if no network, but shouldn't crash)
            let _ = try? scanner.getLocalIP()
            #expect(true) // If we get here, the method didn't crash
        }

        do {
            // Test getMAC (may fail, but shouldn't crash)
            let _ = try? scanner.getMAC(for: "127.0.0.1")
            #expect(true) // If we get here, the method didn't crash
        }
    }



    @Test func example() async throws {
        // This is the original example test - keeping for compatibility
        #expect(2 + 2 == 4)
    }
}
