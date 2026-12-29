import Foundation

// MARK: - Interface Segregation: Network Protocols

/// Protocol for IP address operations
public protocol IPAddressResolver {
    func getLocalIP() throws -> String?
    func getSubnetIPs(for ip: String) throws -> [String]
}

/// Protocol for MAC address operations
public protocol MACAddressResolver {
    func getMAC(for ip: String) throws -> String?
    func getVendor(from mac: String, completion: @Sendable @escaping (String?) -> Void)
    func getVendorSync(from mac: String) throws -> String?
}

/// Protocol for device discovery
public protocol DeviceDiscoverer {
    func discoverDevice(at ip: String) throws -> (mac: String?, vendor: String?)
}

/// Combined protocol for full network scanning
public protocol ARPServiceProtocol: IPAddressResolver, MACAddressResolver, DeviceDiscoverer {}

/// Handles network scanning operations including ARP, MAC lookup, and subnet discovery.
public final class ARPService: ARPServiceProtocol, Sendable {
    actor ARPCache {
        struct LocalIPEntry {
            let ip: String
            let timestamp: Date
        }

        struct SubnetEntry {
            let ips: [String]
            let timestamp: Date
        }

        private var local: LocalIPEntry?
        private var subnets: [String: SubnetEntry] = [:]
        let localTTL: TimeInterval = 30
        let subnetTTL: TimeInterval = 300

        func getLocal(now: Date = Date()) -> (ip: String?, expired: Bool) {
            guard let entry = local else { return (nil, true) }
            return (entry.ip, now.timeIntervalSince(entry.timestamp) >= localTTL)
        }

        func updateLocal(_ ip: String, now: Date = Date()) {
            local = LocalIPEntry(ip: ip, timestamp: now)
        }

        func getSubnet(key: String, now: Date = Date()) -> (ips: [String]?, expired: Bool) {
            guard let entry = subnets[key] else { return (nil, true) }
            return (entry.ips, now.timeIntervalSince(entry.timestamp) >= subnetTTL)
        }

        func updateSubnet(key: String, ips: [String], now: Date = Date()) {
            subnets[key] = SubnetEntry(ips: ips, timestamp: now)
        }
    }

    private let cache = ARPCache()
    private let ouiLoader = OUILoader()
    private let worker: ARPWorker
    private let simulatedSubnetIPs: [String]?
    private let simulatedDiscover: (@Sendable (String) async throws -> (String?, String?))?

    public init(
        simulatedSubnetIPs: [String]? = nil,
        simulatedDiscover: (@Sendable (String) async throws -> (String?, String?))? = nil
    ) {
        worker = ARPWorker()
        self.simulatedSubnetIPs = simulatedSubnetIPs
        self.simulatedDiscover = simulatedDiscover
    }

    init(worker: ARPWorker) {
        self.worker = worker
        simulatedSubnetIPs = nil
        simulatedDiscover = nil
    }

    // MARK: - IP Address Operations

    public func getSubnetIPs(for ip: String) throws -> [String] {
        try calculateSubnetIPs(from: ip)
    }

    public func getLocalIP() throws -> String? {
        ARPTableParser.primaryLocalIPv4()
    }

    public func getLocalIPAsync(forceRefresh: Bool = false) async throws -> String? {
        let cached = await cache.getLocal()
        if let ip = cached.ip, !cached.expired, !forceRefresh { return ip }
        guard let ip = try await worker.getLocalIP() else { return nil }
        await cache.updateLocal(ip)
        return ip
    }

    public func refreshLocalIPIfStale() async {
        let cached = await cache.getLocal()
        if cached.expired, let ip = try? await worker.getLocalIP() {
            await cache.updateLocal(ip)
        }
    }

    public func calculateSubnetIPs(from ip: String) throws -> [String] {
        let components = ip.split(separator: ".")
        guard components.count == 4 else { throw BonjourScannerError.subnetCalculationFailed(ip: ip) }
        let baseIP = "\(components[0]).\(components[1]).\(components[2])."
        let hostOctet = Int(components[3]) ?? 0
        var ips: [String] = []
        ips.reserveCapacity(253)
        for octet in 1 ... 254 where octet != hostOctet {
            ips.append("\(baseIP)\(octet)")
        }
        Task { await cache.updateSubnet(key: ip, ips: ips) }
        return ips
    }

    public func calculateSubnetIPsAsync(from ip: String, forceRefresh: Bool = false) async throws -> [String] {
        let cached = await cache.getSubnet(key: ip)
        if let ips = cached.ips, !cached.expired, !forceRefresh { return ips }
        let fresh = try await worker.calculateSubnetIPs(from: ip)
        await cache.updateSubnet(key: ip, ips: fresh)
        return fresh
    }

    // MARK: - Deprecated Sync Protocol Conformances

    @available(*, deprecated, message: "Synchronous API removed; use async discoverDevice instead")
    public func discoverDevice(at ip: String) throws -> (mac: String?, vendor: String?) {
        throw BonjourScannerError.arpResolutionFailed(ip: ip)
    }

    @available(*, deprecated, message: "Synchronous API removed; use async getMAC instead")
    public func getMAC(for ip: String) throws -> String? {
        throw BonjourScannerError.macLookupFailed(ip: ip)
    }

    // MARK: - Vendor & ARP Table Operations

    public func getVendor(from mac: String, completion: @Sendable @escaping (String?) -> Void) {
        ouiLoader.getVendor(for: mac, completion: completion)
    }

    public func getVendorSync(from mac: String) throws -> String? {
        guard let vendor = ouiLoader.getVendorSync(for: mac) else {
            throw BonjourScannerError.vendorLookupFailed(mac: mac)
        }
        return vendor
    }

    public func getARPTable() -> [String: String] {
        ARPTableParser.readRoutingARPTable()
    }

    // MARK: - Async APIs

    public func getMAC(for ip: String) async throws -> String? {
        try await worker.getMAC(for: ip)
    }

    public func cancelActiveARPProcesses() async {
        await worker.cancelActiveProcesses()
    }

    public func discoverDevice(at ip: String) async throws -> (mac: String?, vendor: String?) {
        if let simulatedDiscover {
            let (mac, vendor) = try await simulatedDiscover(ip)
            return (mac: mac, vendor: vendor)
        }
        let mac = try await worker.getMAC(for: ip)
        let vendor = mac.flatMap { try? getVendorSync(from: $0) }
        return (mac: mac, vendor: vendor)
    }

    public func scanLocalSubnetAsync() async throws -> [String] {
        if let simulatedSubnetIPs { return simulatedSubnetIPs }
        return try await worker.scanLocalSubnet()
    }
}
