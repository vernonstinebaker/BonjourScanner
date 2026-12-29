//
//  BonjourService.swift
//  BonjourScanner
//
//  Handles Bonjour/mDNS service discovery and device registration
//

import Foundation

@MainActor
public class BonjourService: NSObject, @MainActor NetServiceDelegate {
    private var deviceStore: DeviceStore?
    private let logger: LoggingService.Logger
    private let loggingCoordinator: LoggingCoordinator
    private let browserHandle: BonjourBrowserHandle
    private var eventsTask: Task<Void, Never>?

    // Deduplication for resolves
    private var inFlightResolveKeys: Set<String> = []
    private var recentResolves: [String: Date] = [:]
    private let resolveCooldown: TimeInterval = 10

    /// Bonjour discovery components (legacy removed)
    private var resolvingServices: Set<NetService> = []

    /// State management
    private var isPaused: Bool = false

    public init(
        logger: LoggingService.Logger,
        loggingCoordinator: LoggingCoordinator,
        browser: BonjourBrowser
    ) { // keep param for existing call sites, convert to handle
        browserHandle = browser.makeHandle()
        self.logger = logger
        self.loggingCoordinator = loggingCoordinator

        super.init()
    }

    /// Set the device store after initialization
    public func setDeviceStore(_ deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
    }

    // MARK: - Public Interface

    /// Starts Bonjour service discovery (resumes if previously stopped)
    public func startDiscovery() {
        isPaused = false
        loggingCoordinator.log("🚀 Starting Bonjour service discovery (BonjourBrowser)", level: .info)
        browserHandle.start()
        startEventListener()
    }

    /// Restarts Bonjour service discovery, clearing stale resolve cooldowns and re-querying mDNS
    public func restartDiscovery() {
        isPaused = false
        resolvingServices.forEach { $0.stop() }
        resolvingServices.removeAll()
        inFlightResolveKeys.removeAll()
        recentResolves.removeAll()
        loggingCoordinator.log("🔄 Restarting Bonjour service discovery (BonjourBrowser)", level: .info)
        browserHandle.restart()
        startEventListener()
    }

    private func startEventListener() {
        // Keep a single consumer on the AsyncStream across stop/start/restart;
        // cancelling an active AsyncStream iterator permanently terminates it.
        guard eventsTask == nil else { return }
        eventsTask = Task { [weak self] in
            guard let self else { return }
            for await event in browserHandle.events() {
                if Task.isCancelled { break }
                switch event {
                case let .found(name, type, domain):
                    guard !isPaused else { continue }
                    // Deduplicate frequent or concurrent resolves
                    pruneRecentResolves()
                    let key = serviceKey(name: name, type: type, domain: domain)
                    guard !inFlightResolveKeys.contains(key), recentResolves[key] == nil else {
                        loggingCoordinator.log("⏭️ Skip duplicate resolve for \(name) (\(type))", level: .debug)
                        continue
                    }
                    inFlightResolveKeys.insert(key)
                    let service = NetService(domain: domain, type: type, name: name)
                    service.delegate = self
                    resolvingServices.insert(service)
                    service.resolve(withTimeout: 5.0)
                    loggingCoordinator.log("🔍 Found service instance: \(name) (\(type)) - Resolving...", level: .debug)
                case let .removed(name, type, _):
                    guard !isPaused else { continue }
                    loggingCoordinator.log("❌ Service removed: \(name) (\(type))", level: .info)
                case let .error(message):
                    loggingCoordinator.log("⚠️ Browser error: \(message)", level: .warn)
                }
            }
            eventsTask = nil
        }
    }

    /// Stops Bonjour service discovery
    public func stopDiscovery() {
        isPaused = true
        browserHandle.stop()
        loggingCoordinator.log("🛑 Stopped Bonjour service discovery", level: .info)
    }

    /// Gets the current status of Bonjour discovery
    public func getDiscoveryStatus() -> String {
        let resolvingCount = resolvingServices.count
        let recentCount = recentResolves.count
        return "Bonjour Status: \(resolvingCount) resolving, \(recentCount) recently resolved"
    }

    // MARK: - Helpers

    private func serviceKey(name: String, type: String, domain: String) -> String { "\(name)|\(type)|\(domain)" }
    private func serviceKey(_ service: NetService) -> String { serviceKey(
        name: service.name,
        type: service.type,
        domain: service.domain.isEmpty ? "local." : service.domain
    ) }
    private func pruneRecentResolves() {
        let cutoff = Date().addingTimeInterval(-resolveCooldown)
        recentResolves = recentResolves.filter { $0.value >= cutoff }
    }

    // MARK: - NetServiceDelegate

    public func netServiceDidResolveAddress(_ service: NetService) {
        resolvingServices.remove(service)
        // Update dedupe state
        let key = serviceKey(service)
        inFlightResolveKeys.remove(key)
        recentResolves[key] = Date()

        let hostname = service.hostName ?? "Unknown"
        let port = service.port
        let serviceType = service.type.replacingOccurrences(of: ".local.", with: "")

        let (ipv4Addresses, ipv6Addresses) = extractAddresses(from: service)
        let allIPs = Set(ipv4Addresses + ipv6Addresses)
        let model = extractModelHint(from: service)
        let deviceKey = IPHeuristics.bestDisplayIP(allIPs)
            ?? (hostname != "Unknown" ? hostname : (ipv4Addresses.first ?? ipv6Addresses.first ?? hostname))
        let serviceInfo = ServiceInfo(name: service.name, port: port, type: serviceType)

        Task {
            deviceStore?.updateDeviceWithBonjourInfo(
                key: deviceKey,
                hostname: hostname,
                ips: allIPs,
                services: [serviceInfo],
                modelHint: model
            )
            loggingCoordinator.log(
                "✅ Resolved service: \(service.name) -> \(hostname):\(port) (\(serviceType))",
                level: .info
            )
        }
    }

    private func extractAddresses(from service: NetService) -> (ipv4: [String], ipv6: [String]) {
        var ipv4Addresses: [String] = []
        var ipv6Addresses: [String] = []
        guard let addresses = service.addresses else { return (ipv4Addresses, ipv6Addresses) }

        for addressData in addresses {
            addressData.withUnsafeBytes { buffer in
                guard let baseAddress = buffer.baseAddress else { return }
                let sockaddr = baseAddress.assumingMemoryBound(to: sockaddr.self)
                var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                guard
                    getnameinfo(
                        sockaddr,
                        socklen_t(addressData.count),
                        &hostBuffer,
                        socklen_t(hostBuffer.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0,
                    let ipAddress = String(
                        bytes: hostBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) },
                        encoding: .utf8
                    ) else { return }
                if ipAddress.contains(":") {
                    ipv6Addresses.append(ipAddress)
                } else {
                    ipv4Addresses.append(ipAddress)
                }
            }
        }
        return (ipv4Addresses, ipv6Addresses)
    }

    private func extractModelHint(from service: NetService) -> String? {
        guard let txtData = service.txtRecordData() else { return nil }
        let txtDict = NetService.dictionary(fromTXTRecord: txtData)
        guard
            let modelData = txtDict["model"] ?? txtDict["deviceModel"],
            let modelString = String(data: modelData, encoding: .utf8), !modelString.isEmpty else { return nil }
        return modelString
    }

    public func netService(_ service: NetService, didNotResolve errorDict: [String: NSNumber]) {
        resolvingServices.remove(service)
        inFlightResolveKeys.remove(serviceKey(service))
        let errorCode = errorDict[NetService.errorCode] ?? NSNumber(value: -1)
        loggingCoordinator.log("⚠️ Failed to resolve service \(service.name): \(errorCode)", level: .warn)
    }

    // MARK: - Test Hooks

    #if DEBUG
        // Simulate a resolved service (used by existing tests prior to stream refactor)
        // swiftlint:disable:next function_parameter_count - // reason: existing debug test hook
        func __test_simulateResolved(
            name: String,
            type: String,
            domain: String,
            host: String,
            ips: [String],
            port: Int
        ) {
            let serviceInfo = ServiceInfo(
                name: name,
                port: port,
                type: type.replacingOccurrences(of: ".local.", with: "")
            )
            Task {
                deviceStore?.updateDeviceWithBonjourInfo(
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

    // (BJS-10) selectBestNetworkIP replaced by centralized IPHeuristics.bestDisplayIP
}
