//
//  BonjourService.swift
//  BonjourScanner
//
//  Handles Bonjour/mDNS service discovery and device registration
//

import Foundation

class BonjourService: NSObject, NetServiceDelegate {
    private var deviceStore: DeviceStore!
    private let logger: LoggingService.Logger
    private let loggingCoordinator: LoggingCoordinator
    private let browser: BonjourBrowser
    private var eventsTask: Task<Void, Never>?

    // Deduplication for resolves
    private var inFlightResolveKeys: Set<String> = []
    private var recentResolves: [String: Date] = [:]
    private let resolveCooldown: TimeInterval = 10

    // Bonjour discovery components (legacy removed)
    private var resolvingServices: Set<NetService> = []

    // State management
    private var isPaused: Bool = false

    init(logger: LoggingService.Logger,
          loggingCoordinator: LoggingCoordinator,
          browser: BonjourBrowser) {
        self.logger = logger
        self.loggingCoordinator = loggingCoordinator
        self.browser = browser

        super.init()
    }

    /// Set the device store after initialization
    func setDeviceStore(_ deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
    }

    // MARK: - Public Interface

    /// Starts Bonjour service discovery
    func startDiscovery() {
        guard !isPaused else {
            loggingCoordinator.log("⚠️ Discovery is paused, not starting", level: .warn)
            return
        }
        loggingCoordinator.log("🚀 Starting Bonjour service discovery (BonjourBrowser)", level: .info)
        browser.start()
        // Listen to browser events and resolve services as they arrive
        eventsTask?.cancel()
        eventsTask = Task { [weak self] in
            guard let self = self else { return }
            for await event in self.browser.events() {
                switch event {
                case let .found(name, type, domain):
                    // Deduplicate frequent or concurrent resolves
                    self.pruneRecentResolves()
                    let key = self.serviceKey(name: name, type: type, domain: domain)
                    guard !self.inFlightResolveKeys.contains(key), self.recentResolves[key] == nil else {
                        self.loggingCoordinator.log("⏭️ Skip duplicate resolve for \(name) (\(type))", level: .debug)
                        continue
                    }
                    self.inFlightResolveKeys.insert(key)
                    let service = NetService(domain: domain, type: type, name: name)
                    service.delegate = self
                    self.resolvingServices.insert(service)
                    service.resolve(withTimeout: 5.0)
                    self.loggingCoordinator.log("🔍 Found service instance: \(name) (\(type)) - Resolving...", level: .debug)
                case let .removed(name, type, _):
                    self.loggingCoordinator.log("❌ Service removed: \(name) (\(type))", level: .info)
                case let .error(message):
                    self.loggingCoordinator.log("⚠️ Browser error: \(message)", level: .warn)
                }
            }
        }
    }

    /// Stops Bonjour service discovery
    func stopDiscovery() {
        isPaused = true
        browser.stop()
        eventsTask?.cancel()
        eventsTask = nil
        loggingCoordinator.log("🛑 Stopped Bonjour service discovery", level: .info)
    }

    /// Gets the current status of Bonjour discovery
    func getDiscoveryStatus() -> String {
        let resolvingCount = resolvingServices.count
        let recentCount = recentResolves.count
        return "Bonjour Status: \(resolvingCount) resolving, \(recentCount) recently resolved"
    }

    // MARK: - Helpers
    private func serviceKey(name: String, type: String, domain: String) -> String { "\(name)|\(type)|\(domain)" }
    private func serviceKey(_ service: NetService) -> String { serviceKey(name: service.name, type: service.type, domain: service.domain.isEmpty ? "local." : service.domain) }
    private func pruneRecentResolves() {
        let cutoff = Date().addingTimeInterval(-resolveCooldown)
        recentResolves = recentResolves.filter { $0.value >= cutoff }
    }

    // MARK: - NetServiceDelegate

    func netServiceDidResolveAddress(_ service: NetService) {
        resolvingServices.remove(service)
        // Update dedupe state
        let key = serviceKey(service)
        inFlightResolveKeys.remove(key)
        recentResolves[key] = Date()

        let hostname = service.hostName ?? "Unknown"
        let port = service.port
        let serviceType = service.type.replacingOccurrences(of: ".local.", with: "")

        // Extract IP addresses from service addresses
        var ipv4Addresses: [String] = []
        var ipv6Addresses: [String] = []

        if let addresses = service.addresses {
            for addressData in addresses {
                addressData.withUnsafeBytes { buffer in
                    guard let baseAddress = buffer.baseAddress else { return }
                    let sockaddr = baseAddress.assumingMemoryBound(to: sockaddr.self)

                    var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(sockaddr, socklen_t(addressData.count),
                                   &hostBuffer, socklen_t(hostBuffer.count),
                                   nil, 0, NI_NUMERICHOST) == 0,
                       let ipAddress = String(cString: hostBuffer, encoding: .utf8) {
                        if ipAddress.contains(":") {
                            ipv6Addresses.append(ipAddress)
                        } else {
                            ipv4Addresses.append(ipAddress)
                        }
                    }
                }
            }
        }

        // Extract model information from TXT record
        var model: String?
        if let txtData = service.txtRecordData() {
            let txtDict = NetService.dictionary(fromTXTRecord: txtData)
            if let modelData = txtDict["model"] ?? txtDict["deviceModel"],
               let modelString = String(data: modelData, encoding: .utf8), !modelString.isEmpty {
                model = modelString
            }
        }

        // Determine the best device key - prioritize consistency
        let deviceKey: String
        if let bestIP = selectBestNetworkIP(from: Set(ipv4Addresses + ipv6Addresses)) {
            // Use IP as key for consistency - this prevents hostname changes from creating duplicates
            deviceKey = bestIP
        } else if hostname != "Unknown" {
            deviceKey = hostname
        } else {
            deviceKey = ipv4Addresses.first ?? ipv6Addresses.first ?? hostname
        }

        // Create service info
        let serviceInfo = ServiceInfo(name: service.name, port: port, type: serviceType)

        // Update device store with Bonjour information
        Task {
            deviceStore.updateDeviceWithBonjourInfo(
                key: deviceKey,
                hostname: hostname,
                ips: Set(ipv4Addresses + ipv6Addresses),
                services: [serviceInfo],
                modelHint: model
            )

            loggingCoordinator.log("✅ Resolved service: \(service.name) -> \(hostname):\(port) (\(serviceType))", level: .info)
        }
    }

    func netService(_ service: NetService, didNotResolve errorDict: [String: NSNumber]) {
        resolvingServices.remove(service)
        inFlightResolveKeys.remove(serviceKey(service))
        let errorCode = errorDict[NetService.errorCode] ?? NSNumber(value: -1)
        loggingCoordinator.log("⚠️ Failed to resolve service \(service.name): \(errorCode)", level: .warn)
    }
    
    // MARK: - Test Hooks
    #if DEBUG
    /// Simulate a resolved service (used by existing tests prior to stream refactor)
    func __test_simulateResolved(name: String, type: String, domain: String, host: String, ips: [String], port: Int) {
        // Build a NetService object to leverage existing resolution code path minimally
        // Instead of fully mocking addresses, directly update device store.
        let serviceInfo = ServiceInfo(name: name, port: port, type: type.replacingOccurrences(of: ".local.", with: ""))
        Task {
            deviceStore.updateDeviceWithBonjourInfo(
                key: host,
                hostname: host,
                ips: Set(ips),
                services: [serviceInfo]
            )
            loggingCoordinator.log("🧪 Test simulate resolved: \(name) -> \(host):\(port) (", level: .debug)
        }
    }
    #endif
    
    // MARK: - Helper Methods
    #if DEBUG
    func __test_getInFlightCount() -> Int { inFlightResolveKeys.count }
    #endif

    /// Selects the best network IP for device identification
    private func selectBestNetworkIP(from ips: Set<String>) -> String? {
        let ipv4Addresses = ips.filter { !$0.contains(":") }

        // Prioritize private network IPs over localhost/link-local
        let prioritizedIPs = ipv4Addresses.map { ip -> (ip: String, priority: Int) in
            if ip.hasPrefix("127.") {
                return (ip, 0) // localhost - lowest priority
            } else if ip.hasPrefix("169.254.") {
                return (ip, 1) // link-local - low priority
            } else if ip.hasPrefix("192.168.") || ip.hasPrefix("10.") ||
                      (ip.hasPrefix("172.") && {
                          let components = ip.split(separator: ".")
                          guard components.count >= 2, let secondOctet = Int(components[1]) else { return false }
                          return secondOctet >= 16 && secondOctet <= 31
                      }()) {
                return (ip, 3) // private network - highest priority
            } else {
                return (ip, 2) // other IPs - medium priority
            }
        }

        return prioritizedIPs.sorted { $0.priority > $1.priority }.first?.ip
    }
}
