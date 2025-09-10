import Foundation
import Combine

class BonjourScanner: NSObject, NetServiceBrowserDelegate, NetServiceDelegate, ObservableObject {
    private let repository = DeviceRepository.Repository()
    private let logger = LoggingService.Logger(maxSize: 400)
    private let ouiLoader = OUILoader()
    private let snapshotStore = SnapshotStore.Store(fileURL: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!.appendingPathComponent("devices_snapshot.json"))
    private let wildcardBrowser = NetServiceBrowser()
    private var serviceBrowsers: [String: NetServiceBrowser] = [:]
    private var discoveredServices: [String: [NetService]] = [:]
    @Published private(set) var devices: [String: Device] = [:]
    @Published var debugLog: [String] = []
    @Published var isPaused: Bool = false
    private var pingedHosts: Set<String> = []
    private var updateTimer: Timer?
    internal var fallbackStarted = false

    struct Device: Codable { var hostname: String; var ips: Set<String>; var services: Set<ServiceInfo>; var mac: String?; var vendor: String?; var deviceType: String?; var modelHint: String?; var deviceTypeConfidence: DeviceTypeConfidence = .unknown; var classificationReason: String? }
    enum DeviceTypeConfidence: Int, Comparable, CustomStringConvertible, Codable { case unknown=0, low=1, medium=2, high=3; static func < (l:Self,r:Self)->Bool { l.rawValue<r.rawValue }; var description:String { ["Unknown","Low","Medium","High"][rawValue] } }
    struct Classification: Codable { let type: String?; let confidence: DeviceTypeConfidence; let reason: String }

    override init() { super.init(); wildcardBrowser.delegate = self }

    // MARK: - Controls
    func startBrowsing() {
        guard !isPaused else { return }
        log("Starting wildcard browse _services._dns-sd._udp")
        wildcardBrowser.searchForServices(ofType: "_services._dns-sd._udp", inDomain: "local.")
        if !fallbackStarted { startFallbackBrowsers() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self else { return }
            Task {
                let devices = await self.repository.getDevices()
                if devices.isEmpty { self.startFallbackBrowsers() }
            }
        }
    }

    func pause() {
        guard !isPaused else { return }
        isPaused = true
        wildcardBrowser.stop()
        serviceBrowsers.values.forEach { $0.stop() }
        log("Scanning paused")
    }

    func resume() {
        guard isPaused else { return }
        isPaused = false
        log("Resuming scan")
        startBrowsing()
    }

    func refresh() {
        log("Manual refresh")
        Task {
            await repository.clear()
            await updatePublishedDevices()
        }
        discoveredServices.removeAll()
        pingedHosts.removeAll()
        serviceBrowsers.values.forEach { $0.stop() }
        serviceBrowsers.removeAll()
        wildcardBrowser.stop()
        fallbackStarted = false
        if !isPaused { startBrowsing() }
    }

    // MARK: - Device Management
    private func updatePublishedDevices() async {
        let currentDevices = await repository.getDevices()
        await MainActor.run {
            self.devices = currentDevices
        }
    }

    func getDevice(_ key: String) async -> Device? {
        await repository.getDevice(key: key)
    }

    func updateDevice(_ key: String, device: Device) async {
        await repository.updateDevice(key: key, device: device)
        await updatePublishedDevices()
    }

    func removeDevice(_ key: String) async {
        await repository.removeDevice(key: key)
        await updatePublishedDevices()
    }

    func clearDevices() async {
        await repository.clear()
        await updatePublishedDevices()
    }

    // MARK: - Persistence
    func saveSnapshot(metadata: [String: String] = [:]) async throws {
        let currentDevices = await repository.getDevices()
        try snapshotStore.save(devices: currentDevices, metadata: metadata)
        log("Snapshot saved with \(currentDevices.count) devices")
    }

    func loadSnapshot() async throws {
        guard let loadedDevices = try snapshotStore.load() else {
            log("No snapshot found to load")
            return
        }
        // Clear current devices and load from snapshot
        await repository.clear()
        for (key, device) in loadedDevices {
            await repository.updateDevice(key: key, device: device)
        }
        await updatePublishedDevices()
        log("Snapshot loaded with \(loadedDevices.count) devices")
    }

    // MARK: - OUI

    internal func startFallbackBrowsers() {
        guard !fallbackStarted else { return }
        fallbackStarted = true
        let types = [
            "_http._tcp.", "_https._tcp.", "_ssh._tcp.", "_smb._tcp.",
            "_afpovertcp._tcp.", "_airplay._tcp.", "_raop._tcp.", "_hap._tcp.",
            "_homekit._tcp.", "_miio._udp.", "_ipp._tcp.", "_printer._tcp.",
            "_googlecast._tcp.", "_spotify-connect._tcp."
        ]
        log("Fallback browse: \(types.joined(separator: ", "))")
        for t in types where serviceBrowsers[t] == nil {
            let b = NetServiceBrowser()
            b.delegate = self
            b.searchForServices(ofType: t, inDomain: "local.")
            serviceBrowsers[t] = b
        }
    }

    private func log(_ msg: String) {
        let stamp = String(format: "%0.3f", Date().timeIntervalSince1970)
        let line = "[\(stamp)] \(msg)"
        print(line)
        Task {
            await logger.log(line)
            let logs = await logger.getLogs()
            DispatchQueue.main.async {
                self.debugLog = logs
            }
        }
    }

    // MARK: - Browser Delegate
    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        if browser == wildcardBrowser {
            let t = service.name.hasSuffix(".") ? service.name : service.name + "."
            guard serviceBrowsers[t] == nil else { return }
            log("Discovered type: \(t)")
            let b = NetServiceBrowser()
            b.delegate = self
            b.searchForServices(ofType: t, inDomain: "local.")
            serviceBrowsers[t] = b
        } else {
            service.delegate = self
            service.resolve(withTimeout: 5.0)
            if discoveredServices[service.type] == nil { discoveredServices[service.type] = [] }
            discoveredServices[service.type]?.append(service)
            log("Found instance: \(service.name) \(service.type)")
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        guard browser != wildcardBrowser else { return }
        if var list = discoveredServices[service.type] {
            list.removeAll { $0 == service }
            if list.isEmpty {
                discoveredServices.removeValue(forKey: service.type)
            } else {
                discoveredServices[service.type] = list
            }
        }
    }
    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) { }

    // MARK: - Service Delegate
    func netServiceDidResolveAddress(_ service: NetService) {
        let trimmed = service.type.replacingOccurrences(of: ".local.", with: "")
        let host = service.hostName ?? "Unknown"
        var ipv4: [String] = []
        var ipv6: [String] = []
        guard let addrs = service.addresses, !addrs.isEmpty else { return }

        for data in addrs {
            data.withUnsafeBytes { buf in
                guard let base = buf.baseAddress else { return }
                let sa = base.assumingMemoryBound(to: sockaddr.self)
                var pres = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(sa, socklen_t(data.count), &pres, socklen_t(pres.count), nil, 0, NI_NUMERICHOST) == 0,
                   let ip = String(cString: pres, encoding: .utf8) {
                    ip.contains(":") ? ipv6.append(ip) : ipv4.append(ip)
                }
            }
        }

        let key = host != "Unknown" ? host : (ipv4.first ?? ipv6.first ?? host)
        var model: String? = nil
        if let txt = service.txtRecordData() {
            let dict = NetService.dictionary(fromTXTRecord: txt)
            if let md = dict["model"], let s = String(data: md, encoding: .utf8), !s.isEmpty {
                model = s
            } else if let dm = dict["deviceModel"], let s2 = String(data: dm, encoding: .utf8), !s2.isEmpty {
                model = s2
            }
        }

        Task { [weak self] in
            guard let self else { return }
            var device = await self.repository.getDevice(key: key) ?? Device(hostname: host, ips: Set(ipv4 + ipv6), services: [], mac: nil, vendor: nil, deviceType: nil, modelHint: model)

            if let m = model, device.modelHint == nil {
                device.modelHint = m
            }
            device.ips.formUnion(ipv4 + ipv6)
            device.services.insert(ServiceInfo(name: service.name, port: service.port, type: trimmed))

            await self.repository.updateDevice(key: key, device: device)
            await self.updatePublishedDevices()
            await self.applyClassification(for: key)
        }

        if let targetIP = ipv4.first ?? ipv6.first, !pingedHosts.contains(targetIP) {
            pingedHosts.insert(targetIP)
            DispatchQueue.global().async { [weak self] in
                self?.pingAndGetMAC(for: targetIP, hostname: key)
            }
        }
        log("Resolved: \(service.name) -> \(host) :\(service.port)")
    }
    func netService(_ service: NetService, didNotResolve errorDict: [String : NSNumber]) { }

    // MARK: - MAC/Vendor
    private func pingAndGetMAC(for ip: String, hostname: String) {
        guard !ip.contains(":") else { return }
        if let mac = getMACFromARP(for: ip) {
            Task { [weak self] in
                guard let self else { return }
            guard var device = await self.repository.getDevice(key: hostname) else { return }
                device.mac = mac
                device.vendor = self.getVendor(from: mac)
                await self.repository.updateDevice(key: hostname, device: device)
                await self.updatePublishedDevices()
                await self.applyClassification(for: hostname)
            }
            return
        }
        #if os(macOS)
        triggerARPResolution(ip: ip)
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self else { return }
            if let mac = self.getMACFromARP(for: ip) {
                Task { [weak self] in
                    guard let self else { return }
                guard var device = await self.repository.getDevice(key: hostname) else { return }
                    device.mac = mac
                    device.vendor = self.getVendor(from: mac)
                    await self.repository.updateDevice(key: hostname, device: device)
                    await self.updatePublishedDevices()
                    await self.applyClassification(for: hostname)
                }
            }
        }
        #else
        Task { [weak self] in
            guard let self else { return }
                guard var device = await self.repository.getDevice(key: hostname) else { return }
            device.mac = "Not available on iOS"
            await self.repository.updateDevice(key: hostname, device: device)
            await self.updatePublishedDevices()
            await self.applyClassification(for: hostname)
        }
        #endif
    }
#if os(macOS)
    private func triggerARPResolution(ip: String) {
        ip.withCString { cStr in
            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = in_port_t(9).bigEndian
            inet_aton(cStr, &addr.sin_addr)
            let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            if sock >= 0 {
                var one: UInt8 = 0
                withUnsafePointer(to: &addr) { ptr in
                    ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                        _ = withUnsafePointer(to: &one) { b in
                            sendto(sock, b, 1, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
                close(sock)
            }
        }
    }
#endif
    private func getMACFromARP(for ip: String) -> String? {
        #if os(macOS)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        proc.arguments = ["-n", ip]
        let pipe = Pipe()
        proc.standardOutput = pipe
        try? proc.run()
        proc.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let out = String(data: data, encoding: .utf8) else { return nil }
        return parseMAC(from: out)
        #else
        return nil
        #endif
    }

    private func parseMAC(from output: String) -> String? {
        guard !output.contains("incomplete") else { return nil }
        guard let r = output.range(of: "at [0-9a-f:]{17}", options: .regularExpression) else { return nil }
        return String(output[r]).replacingOccurrences(of: "at ", with: "")
    }

    private func getVendor(from mac: String) -> String? {
        ouiLoader.getVendor(for: mac)
    }

    // MARK: - Classification (delegated)
    func classifyDevice(hostname: String, services: Set<ServiceInfo>) async -> Classification {
        let device = await repository.getDevice(key: hostname)
        let ctx = DeviceClassifier.Context(
            hostname: hostname,
            vendor: device?.vendor,
            modelHint: device?.modelHint,
            services: services
        )
        let r = DeviceClassifier.classify(ctx)
        func map(_ c: DeviceClassifier.DeviceTypeConfidence) -> DeviceTypeConfidence {
            switch c {
            case .unknown: return .unknown
            case .low: return .low
            case .medium: return .medium
            case .high: return .high
            }
        }
        return Classification(type: r.type, confidence: map(r.confidence), reason: r.reason)
    }

    internal func applyClassification(for key: String) async {
        guard var device = await repository.getDevice(key: key) else { return }
        let c = await classifyDevice(hostname: device.hostname, services: device.services)
        if let t = c.type {
            let shouldUpdate = device.deviceType == nil ||
                              c.confidence >= device.deviceTypeConfidence ||
                              (device.deviceType == t && c.confidence > device.deviceTypeConfidence)
            if shouldUpdate {
                device.deviceType = t
                device.deviceTypeConfidence = c.confidence
                device.classificationReason = c.reason
                await repository.updateDevice(key: key, device: device)
                await updatePublishedDevices()
            }
        }
    }

    // MARK: - Service Display Names
    func getServiceDisplayName(port: Int, type: String, name: String) -> String {
        ServiceNameFormatter.displayName(port: port, type: type, instanceName: name)
    }
}
