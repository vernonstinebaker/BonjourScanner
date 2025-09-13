//
//  BonjourService.swift
//  BonjourScanner
//
//  Handles Bonjour/mDNS service discovery and device registration
//

import Foundation

class BonjourService: NSObject, NetServiceBrowserDelegate, NetServiceDelegate {
    private var deviceStore: DeviceStore!
    private let logger: LoggingService.Logger
    private let loggingCoordinator: LoggingCoordinator
    private let browser: BonjourBrowser
    private var eventsTask: Task<Void, Never>?

    // Bonjour discovery components
    private var wildcardBrowser: NetServiceBrowser!
    private var serviceBrowsers: [String: NetServiceBrowser] = [:]
    private var discoveredServices: [String: [NetService]] = [:]
    private var resolvingServices: Set<NetService> = []

    // State management
    private var isPaused: Bool = false
    private var fallbackStarted: Bool = false

    init(logger: LoggingService.Logger,
          loggingCoordinator: LoggingCoordinator,
          browser: BonjourBrowser) {
        self.logger = logger
        self.loggingCoordinator = loggingCoordinator
        self.browser = browser

        super.init()

        setupBonjourBrowsers()
    }

    private func setupBonjourBrowsers() {
        wildcardBrowser = NetServiceBrowser()
        wildcardBrowser.delegate = self
    }

    /// Set the device store after initialization
    func setDeviceStore(_ deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
    }

    // MARK: - Public Interface

    /// Starts Bonjour service discovery
    func startDiscovery() {
        guard !isPaused else {
            loggingCoordinator.log("⚠️ Discovery is paused, not starting")
            return
        }
        loggingCoordinator.log("🚀 Starting Bonjour service discovery (BonjourBrowser)")
        browser.start()
        // Listen to browser events and resolve services as they arrive
        eventsTask?.cancel()
        eventsTask = Task { [weak self] in
            guard let self = self else { return }
            for await event in self.browser.events() {
                switch event {
                case let .found(name, type, domain):
                    let service = NetService(domain: domain, type: type, name: name)
                    service.delegate = self
                    self.resolvingServices.insert(service)
                    service.resolve(withTimeout: 5.0)
                    self.loggingCoordinator.log("🔍 Found service instance: \(name) (\(type)) - Resolving...")
                case let .removed(name, type, _):
                    self.loggingCoordinator.log("❌ Service removed: \(name) (\(type))")
                case let .error(message):
                    self.loggingCoordinator.log("⚠️ Browser error: \(message)")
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
        // Stop legacy browsers if any
        wildcardBrowser.stop()
        serviceBrowsers.values.forEach { $0.stop() }
        serviceBrowsers.removeAll()
        discoveredServices.removeAll()
        loggingCoordinator.log("🛑 Stopped Bonjour service discovery")
    }

    /// Gets the current status of Bonjour discovery
    func getDiscoveryStatus() -> String {
        let browserCount = serviceBrowsers.count + (fallbackStarted ? 1 : 0) // +1 for wildcard
        let resolvingCount = resolvingServices.count
        let discoveredCount = discoveredServices.values.flatMap { $0 }.count

        return "Bonjour Status: \(browserCount) browsers, \(resolvingCount) resolving, \(discoveredCount) discovered services"
    }

    /// Starts fallback browsers for common service types
    private func startFallbackBrowsers() {
        guard !fallbackStarted else {
            loggingCoordinator.log("⚠️ Fallback browsers already started")
            return
        }
        fallbackStarted = true

        let commonServiceTypes = [
            "_http._tcp.", "_https._tcp.", "_ssh._tcp.", "_smb._tcp.",
            "_afpovertcp._tcp.", "_airplay._tcp.", "_raop._tcp.", "_hap._tcp.",
            "_homekit._tcp.", "_miio._udp.", "_ipp._tcp.", "_printer._tcp.",
            "_googlecast._tcp.", "_spotify-connect._tcp.", "_rfb._tcp.",
            "_mediaremotetv._tcp.", "_asquic._udp.", "_companion-link._tcp.",
            "_touch-able._tcp.", "_sleep-proxy._udp.", "_device-info._tcp."
        ]

        loggingCoordinator.log("🔄 Starting fallback browsers for \(commonServiceTypes.count) service types")

        var startedCount = 0
        for serviceType in commonServiceTypes {
            guard serviceBrowsers[serviceType] == nil else {
                loggingCoordinator.log("⚠️ Browser already exists for \(serviceType)")
                continue
            }

            let browser = NetServiceBrowser()
            browser.delegate = self
            browser.searchForServices(ofType: serviceType, inDomain: "local.")
            serviceBrowsers[serviceType] = browser
            startedCount += 1
            loggingCoordinator.log("🔍 Started fallback browser for \(serviceType)")
        }
        loggingCoordinator.log("✅ Started \(startedCount) fallback browsers")
    }

    // MARK: - NetServiceBrowserDelegate

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        if browser == wildcardBrowser {
            // Found a new service type, start browsing for instances of this type
            let serviceType = service.name.hasSuffix(".") ? service.name : service.name + "."
            guard serviceBrowsers[serviceType] == nil else {
                loggingCoordinator.log("⚠️ Service type already being browsed: \(serviceType)")
                return
            }

            loggingCoordinator.log("📋 Discovered service type: \(serviceType)")

            let typeBrowser = NetServiceBrowser()
            typeBrowser.delegate = self
            typeBrowser.searchForServices(ofType: serviceType, inDomain: "local.")
            serviceBrowsers[serviceType] = typeBrowser
            loggingCoordinator.log("🔍 Started browsing for service type: \(serviceType)")
        } else {
            // Found a service instance, start resolving it
            service.delegate = self
            service.resolve(withTimeout: 5.0)
            resolvingServices.insert(service)

            if discoveredServices[service.type] == nil {
                discoveredServices[service.type] = []
            }
            discoveredServices[service.type]?.append(service)

            loggingCoordinator.log("🔍 Found service instance: \(service.name) (\(service.type)) - Resolving...")
        }

        // Start fallback browsers if we haven't already
        if !fallbackStarted {
            startFallbackBrowsers()
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        guard browser != wildcardBrowser else { return }

        if var services = discoveredServices[service.type] {
            services.removeAll { $0 == service }
            if services.isEmpty {
                discoveredServices.removeValue(forKey: service.type)
            } else {
                discoveredServices[service.type] = services
            }
        }

        resolvingServices.remove(service)
        loggingCoordinator.log("❌ Service removed: \(service.name) (\(service.type))")
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        let errorCode = errorDict[NetService.errorCode] ?? NSNumber(value: -1)
        loggingCoordinator.log("⚠️ Browser search failed: \(errorCode)")

        // If wildcard browser fails, try starting fallback browsers immediately
        if browser == wildcardBrowser && !fallbackStarted {
            loggingCoordinator.log("🔄 Wildcard browser failed, starting fallback browsers")
            startFallbackBrowsers()
        }
    }

    // MARK: - NetServiceDelegate

    func netServiceDidResolveAddress(_ service: NetService) {
        resolvingServices.remove(service)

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

            loggingCoordinator.log("✅ Resolved service: \(service.name) -> \(hostname):\(port) (\(serviceType))")
        }
    }

    func netService(_ service: NetService, didNotResolve errorDict: [String: NSNumber]) {
        resolvingServices.remove(service)
        let errorCode = errorDict[NetService.errorCode] ?? NSNumber(value: -1)
        loggingCoordinator.log("⚠️ Failed to resolve service \(service.name): \(errorCode)")
    }

    // MARK: - Helper Methods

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
