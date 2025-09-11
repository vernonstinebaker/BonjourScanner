import Foundation
import Combine

class BonjourScanner: NSObject, NetServiceBrowserDelegate, NetServiceDelegate, ObservableObject {
    private let repository: DeviceRepository.Repository
    private let logger: LoggingService.Logger
    private let networkScanner: NetworkScanner
    private var classificationService: DeviceClassificationService
    private let persistenceService: PersistenceService
    private var loggingCoordinator: LoggingCoordinator!
    public let networkInfo = NetworkInfoService()
    private let wildcardBrowser = NetServiceBrowser()
    private var serviceBrowsers: [String: NetServiceBrowser] = [:]
    private var discoveredServices: [String: [NetService]] = [:]
    @Published var devices: [String: Device] = [:]
    @Published var debugLog: [String] = []
    @Published var isPaused: Bool = false
    @Published var currentError: BonjourScannerError? = nil
    private var pingedHosts: Set<String> = []
    private var updateTimer: Timer?
    internal var fallbackStarted = false
    private var arpScanPerformed = false
    private var hasLoadedOffline = false

    // Performance optimization: background queue for network operations
    private let networkQueue = DispatchQueue(label: "com.bonjourscanner.network", qos: .userInitiated)
    private let processingQueue = DispatchQueue(label: "com.bonjourscanner.processing", qos: .utility)

    // Performance optimization: batch UI updates
    private var pendingUpdates: [String: Device] = [:]
    private var updateWorkItem: DispatchWorkItem?
    private var lastUIUpdateTime: Date = Date.distantPast

    // Offline mode: periodic save timer
    private var offlineSaveTimer: Timer?

    override init() {
        // Use factory pattern for component creation
        let repository = ScannerFactory.createRepository()
        let logger = ScannerFactory.createLogger()
        let networkScanner = ScannerFactory.createNetworkScanner()

        self.repository = repository
        self.logger = logger
        self.networkScanner = networkScanner

        let snapshotStore = ScannerFactory.createSnapshotStore(
            fileURL: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
                .appendingPathComponent("devices_snapshot.json")
        )
        self.classificationService = ScannerFactory.createClassificationService(repository: repository)
        self.persistenceService = ScannerFactory.createPersistenceService(snapshotStore: snapshotStore, repository: repository)

        super.init()

        self.loggingCoordinator = ScannerFactory.createLoggingCoordinator(logger: logger) { [weak self] logs in
            self?.debugLog = logs
        }

        wildcardBrowser.delegate = self
    }

    // MARK: - Factory Pattern for Service Creation

    /// Factory for creating scanner components
    struct ScannerFactory {
        /// Creates a repository instance
        static func createRepository() -> DeviceRepository.Repository {
            DeviceRepository.Repository()
        }

        /// Creates a logging service
        static func createLogger(maxSize: Int = 400) -> LoggingService.Logger {
            LoggingService.Logger(maxSize: maxSize)
        }

        /// Creates a network scanner
        static func createNetworkScanner() -> NetworkScanner {
            NetworkScanner()
        }

        /// Creates a classification service
        static func createClassificationService(repository: DeviceRepository.Repository) -> DeviceClassificationService {
            DeviceClassificationService(repository: repository)
        }

        /// Creates a persistence service
        static func createPersistenceService(snapshotStore: SnapshotStore.Store, repository: DeviceRepository.Repository) -> PersistenceService {
            PersistenceService(snapshotStore: snapshotStore, repository: repository)
        }

        /// Creates a logging coordinator
        static func createLoggingCoordinator(logger: LoggingService.Logger, updateHandler: @escaping ([String]) -> Void) -> LoggingCoordinator {
            LoggingCoordinator(logger: logger, debugLogUpdateHandler: updateHandler)
        }

        /// Creates a snapshot store
        static func createSnapshotStore(fileURL: URL) -> SnapshotStore.Store {
            SnapshotStore.Store(fileURL: fileURL)
        }
    }

    // MARK: - Command Pattern for Operations

    /// Protocol for executable commands
    protocol ScannerCommand {
        func execute() async throws
        var description: String { get }
    }

    /// Start browsing command
    struct StartBrowsingCommand: ScannerCommand {
        private weak var scanner: BonjourScanner?

        init(scanner: BonjourScanner) {
            self.scanner = scanner
        }

        func execute() async throws {
            guard let scanner else { throw BonjourScannerError.unknownError(description: "Scanner deallocated") }
            guard !scanner.isPaused else { return }

            // PHASE 1: FAST - Start Bonjour discovery immediately
            scanner.loggingCoordinator.log("🚀 PHASE 1: Starting Bonjour discovery")
            scanner.wildcardBrowser.searchForServices(ofType: "_services._dns-sd._udp", inDomain: "local.")
            if !scanner.fallbackStarted { scanner.startFallbackBrowsers() }

            // PHASE 2: FAST - Read ARP table immediately (system call, very fast)
            if !scanner.arpScanPerformed {
                scanner.loggingCoordinator.log("⚡ PHASE 2: Reading ARP table for existing MAC addresses")
                scanner.arpScanPerformed = true
                scanner.networkQueue.async { [weak scanner] in
                    Task { @MainActor in
                        scanner?.readARPTableForExistingDevices()
                }
            }
        }

            // PHASE 3: MEDIUM - Schedule subnet scanning (network I/O, background)
            scanner.networkQueue.asyncAfter(deadline: .now() + 2) { [weak scanner] in
                Task { @MainActor in
                    scanner?.loggingCoordinator.log("🔍 PHASE 3: Starting subnet ARP scanning")
                    scanner?.scanLocalSubnet()
                }
            }

            // Brief pause to let initial Bonjour discovery start
            try await Task.sleep(nanoseconds: 500_000_000) // 0.5 seconds

            // Check if we have any devices yet
            let devices = await scanner.repository.getDevices()
            if devices.isEmpty {
                scanner.loggingCoordinator.log("ℹ️ No devices found yet, continuing discovery...")
            } else {
                scanner.loggingCoordinator.log("✅ Found \(devices.count) devices from initial discovery")
            }
        }

        var description: String { "Start optimized device discovery sequence" }
    }

    /// Pause scanning command
    struct PauseCommand: ScannerCommand {
        private weak var scanner: BonjourScanner?

        init(scanner: BonjourScanner) {
            self.scanner = scanner
        }

        func execute() async throws {
            guard let scanner else { throw BonjourScannerError.unknownError(description: "Scanner deallocated") }
            guard !scanner.isPaused else { return }

            scanner.isPaused = true
            scanner.wildcardBrowser.stop()
            scanner.serviceBrowsers.values.forEach { $0.stop() }
            scanner.loggingCoordinator.log("Scanning paused")
        }

        var description: String { "Pause all scanning operations" }
    }

    /// Resume scanning command
    struct ResumeCommand: ScannerCommand {
        private weak var scanner: BonjourScanner?

        init(scanner: BonjourScanner) {
            self.scanner = scanner
        }

        func execute() async throws {
            guard let scanner else { throw BonjourScannerError.unknownError(description: "Scanner deallocated") }
            guard scanner.isPaused else { return }

            scanner.isPaused = false
            scanner.loggingCoordinator.log("Resuming scan")
            try await StartBrowsingCommand(scanner: scanner).execute()
        }

        var description: String { "Resume scanning operations" }
    }

    /// Refresh command
    struct RefreshCommand: ScannerCommand {
        private weak var scanner: BonjourScanner?

        init(scanner: BonjourScanner) {
            self.scanner = scanner
        }

        func execute() async throws {
            guard let scanner else { throw BonjourScannerError.unknownError(description: "Scanner deallocated") }

            scanner.loggingCoordinator.log("Manual refresh")
            await scanner.repository.clear()
            await scanner.updatePublishedDevices()

            scanner.discoveredServices.removeAll()
            scanner.pingedHosts.removeAll()
            scanner.serviceBrowsers.values.forEach { $0.stop() }
            scanner.serviceBrowsers.removeAll()
            scanner.wildcardBrowser.stop()
            scanner.fallbackStarted = false
            scanner.arpScanPerformed = false

            if !scanner.isPaused {
                try await StartBrowsingCommand(scanner: scanner).execute()
            }
        }

        var description: String { "Clear all data and restart scanning" }
    }

    // MARK: - Public Interface (using Command pattern)

    func startBrowsing() {
        if !hasLoadedOffline { return }
        Task {
            do {
                try await StartBrowsingCommand(scanner: self).execute()
            } catch {
                loggingCoordinator.log("Failed to start browsing: \(error.localizedDescription)")
            }
        }
    }

    func setLoadedOffline() {
        hasLoadedOffline = true
    }

    func pause() {
        Task {
            do {
                try await PauseCommand(scanner: self).execute()
            } catch {
                loggingCoordinator.log("Failed to pause: \(error.localizedDescription)")
            }
        }
    }

    func resume() {
        Task {
            do {
                try await ResumeCommand(scanner: self).execute()
            } catch {
                loggingCoordinator.log("Failed to resume: \(error.localizedDescription)")
            }
        }
    }

    func refresh() {
        Task {
            do {
                try await RefreshCommand(scanner: self).execute()
            } catch {
                loggingCoordinator.log("Failed to refresh: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Device Management
    private func updatePublishedDevices() async {
        let currentDevices = await repository.getDevices()
        await MainActor.run {
            self.devices = currentDevices
            // Save to offline storage when devices update
            saveOfflineData()
        }
    }

    // MARK: - Offline Mode
    func saveOfflineData() {
        // Save current devices to offline storage
        Task {
            let currentDevices = await MainActor.run { devices }
            let iCloudStore = ICloudKeyValueStore.shared

            // Save to iCloud if available
            if iCloudStore.isICloudAvailable {
                iCloudStore.saveDevices(currentDevices)
            }

            // Always save to local storage as fallback
            do {
                let data = try JSONEncoder().encode(currentDevices)
                UserDefaults.standard.set(data, forKey: "localDevices")
            } catch {
                loggingCoordinator.log("Failed to save to local storage: \(error)")
            }
        }
    }

    func enableOfflineMode() {
        // Start periodic saves
        offlineSaveTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            // Save every 5 minutes
            Task { @MainActor in
                self?.saveOfflineData()
            }
        }
    }

    /// Merges offline devices with current devices, preserving firstSeen dates
    func mergeOfflineDevices(_ offlineDevices: [String: Device]) async {
        let liveDevices = await MainActor.run { devices }
        var mergedDevices = liveDevices

        for (key, offlineDevice) in offlineDevices {
            if let liveDevice = mergedDevices[key] {
                // Merge live device with offline data, preserving firstSeen
                var mergedDevice = liveDevice
                if mergedDevice.firstSeen == nil {
                    mergedDevice.firstSeen = offlineDevice.firstSeen
                }
                // Keep live device's lastSeen as it's more recent
                mergedDevices[key] = mergedDevice
            } else {
                // Add offline device if not present live
                mergedDevices[key] = offlineDevice
            }
        }

        // Update repository with merged data
        for (key, device) in mergedDevices {
            await repository.updateDevice(key: key, device: device)
        }

        await updatePublishedDevices()
    }

    func disableOfflineMode() {
        offlineSaveTimer?.invalidate()
        offlineSaveTimer = nil
    }

    // Performance optimization: batch UI updates to reduce main thread blocking
    private func scheduleUIUpdate() async {
        updateWorkItem?.cancel()

        // Rate limiting: don't update UI more than once per 500ms during heavy discovery
        let now = Date()
        let timeSinceLastUpdate = now.timeIntervalSince(lastUIUpdateTime)
        let delay: TimeInterval = lastUIUpdateTime == Date.distantPast ? 0 : (timeSinceLastUpdate < 0.5 ? 0.5 : 0.2)

        let workItem = DispatchWorkItem { [weak self] in
            Task { [weak self] in
                self?.lastUIUpdateTime = Date()
                await self?.updatePublishedDevices()
            }
        }

        updateWorkItem = workItem

        // Delay update to batch multiple rapid updates and prevent UI freezing
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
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
        try await persistenceService.saveSnapshot(metadata: metadata)
        let deviceCount = await persistenceService.getSnapshotDeviceCount()
        loggingCoordinator.log("Snapshot saved with \(deviceCount) devices")
    }

    func loadSnapshot() async throws {
        try await persistenceService.loadSnapshot()
        await updatePublishedDevices()
        let deviceCount = await persistenceService.getSnapshotDeviceCount()
        loggingCoordinator.log("Snapshot loaded with \(deviceCount) devices")
    }

    // MARK: - Service Discovery

    internal func startFallbackBrowsers() {
        guard !fallbackStarted else { return }
        fallbackStarted = true
        let types = [
            "_http._tcp.", "_https._tcp.", "_ssh._tcp.", "_smb._tcp.",
            "_afpovertcp._tcp.", "_airplay._tcp.", "_raop._tcp.", "_hap._tcp.",
            "_homekit._tcp.", "_miio._udp.", "_ipp._tcp.", "_printer._tcp.",
            "_googlecast._tcp.", "_spotify-connect._tcp.", "_rfb._tcp.",
            "_sftp-ssh._tcp.", "_companion-link._tcp.", "_remotepairing._tcp.",
            "_apple-mobdev2._tcp.", "_asquic._udp."
        ]
        loggingCoordinator.log("Fallback browse: \(types.joined(separator: ", "))")
        for t in types where serviceBrowsers[t] == nil {
            let b = NetServiceBrowser()
            b.delegate = self
            b.searchForServices(ofType: t, inDomain: "local.")
            serviceBrowsers[t] = b
        }
    }

    // MARK: - Browser Delegate
    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        if browser == wildcardBrowser {
            let t = service.name.hasSuffix(".") ? service.name : service.name + "."
            guard serviceBrowsers[t] == nil else { return }
            loggingCoordinator.log("Discovered type: \(t)")
            let b = NetServiceBrowser()
            b.delegate = self
            b.searchForServices(ofType: t, inDomain: "local.")
            serviceBrowsers[t] = b
        } else {
            service.delegate = self
            service.resolve(withTimeout: 5.0)
            if discoveredServices[service.type] == nil { discoveredServices[service.type] = [] }
            discoveredServices[service.type]?.append(service)
            loggingCoordinator.log("Found instance: \(service.name) \(service.type)")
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
    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) {
        let errorCode = errorDict["NSNetServicesErrorCode"] ?? NSNumber(value: -1)
        loggingCoordinator.log("Browser failed to search: \(errorCode)")

        // If Bonjour fails and we have VPN, ensure ARP scanning is triggered
        if networkInfo.hasVPN && !arpScanPerformed {
            loggingCoordinator.log("Bonjour search failed with VPN active, triggering ARP scanning")
            arpScanPerformed = true
            DispatchQueue.global().async { [weak self] in
                Task { @MainActor in
                    self?.scanLocalSubnet()
                }
            }
        }
    }


    // MARK: - IP Selection Helper

    /// Selects the best network IP for ARP resolution from a set of IP addresses
    /// Prioritizes network IPs over localhost and link-local addresses
    private func selectBestNetworkIP(from ips: Set<String>) -> String? {
        let ipv4Addresses = ips.filter { !$0.contains(":") } // Filter out IPv6

        // Prioritize: network IPs (192.168.x.x, 10.x.x.x, 172.16-31.x.x) > link-local (169.254.x.x) > localhost (127.x.x.x)
        let candidates = ipv4Addresses.map { ip -> (ip: String, priority: Int) in
            if ip.hasPrefix("127.") {
                return (ip, 0) // Lowest priority - localhost
            } else if ip.hasPrefix("169.254.") {
                return (ip, 1) // Low priority - link-local
            } else if ip.hasPrefix("192.168.") || ip.hasPrefix("10.") || (ip.hasPrefix("172.") && {
                // Check if it's in 172.16-31 range
                let components = ip.split(separator: ".")
                guard components.count >= 2, let secondOctet = Int(components[1]) else { return false }
                return secondOctet >= 16 && secondOctet <= 31
            }()) {
                return (ip, 3) // Highest priority - private network
            } else {
                return (ip, 2) // Medium priority - other IPs
            }
        }

        // Sort by priority (highest first) and return the best IP
        return candidates.sorted { $0.priority > $1.priority }.first?.ip
    }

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

        // Make arrays immutable for concurrency safety
        let finalIpv4 = ipv4
        let finalIpv6 = ipv6

        let model: String?
        if let txt = service.txtRecordData() {
            let dict = NetService.dictionary(fromTXTRecord: txt)
            if let md = dict["model"], let s = String(data: md, encoding: .utf8), !s.isEmpty {
                model = s
            } else if let dm = dict["deviceModel"], let s2 = String(data: dm, encoding: .utf8), !s2.isEmpty {
                model = s2
            } else {
                model = nil
            }
        } else {
            model = nil
        }

         // Determine device key with improved logic to prevent splitting services
         let deviceKey: String
         if host != "Unknown" {
             deviceKey = host
             loggingCoordinator.log("DEBUG: Using hostname as device key: '\(deviceKey)'")
         } else {
             // For unknown hostnames, use the best network IP as key to avoid localhost
             let allIPs = Set(finalIpv4 + finalIpv6)
             deviceKey = selectBestNetworkIP(from: allIPs) ?? finalIpv4.first ?? finalIpv6.first ?? host
             loggingCoordinator.log("DEBUG: Using best network IP as device key for unknown hostname: '\(deviceKey)' (from IPs: \(allIPs))")
         }

         // Create ServiceInfo on main actor to avoid Swift 6 isolation issues
         let serviceInfo = ServiceInfo(name: service.name, port: service.port, type: trimmed)

          // Store ping targets to be processed after device is stored
          let allIPs = Set(ipv4 + ipv6)
          let candidateTargets = [
              selectBestNetworkIP(from: allIPs),
              ipv4.first ?? ipv6.first
          ].compactMap { $0 }

           // Special logging for local device (reduced frequency)
           if host.contains("vdsMini") && pingedHosts.isEmpty {
               loggingCoordinator.log("DEBUG: LOCAL DEVICE - Initial ping targets: \(candidateTargets)")
           }

          let pingTargets = candidateTargets.filter { !pingedHosts.contains($0) }

           // Reduced logging for ping filtering (only log if multiple targets)
           if candidateTargets.count > 1 {
               let newTargets = candidateTargets.filter { !pingedHosts.contains($0) }
               if !newTargets.isEmpty {
                   loggingCoordinator.log("DEBUG: Pinging \(newTargets.count) new IPs from \(candidateTargets.count) candidates")
               }
           }

          // Mark IPs as pinged immediately to prevent duplicate pings
          pingTargets.forEach { pingedHosts.insert($0) }

         // Performance optimization: move heavy processing to background queue
         processingQueue.async { [weak self] in
             guard let self else { return }

              // Capture values to avoid Swift 6 concurrency issues
              let capturedDeviceKey = deviceKey
              let capturedHost = host
              let capturedIpv4 = finalIpv4
              let capturedIpv6 = finalIpv6
              let capturedModel = model
             let capturedServiceInfo = serviceInfo
             let capturedPingTargets = pingTargets

              Task {
                  // Re-evaluate device key with async repository access
                  let actualDeviceKey: String
                  if capturedHost == "Unknown", let primaryIP = capturedIpv4.first ?? capturedIpv6.first {
                      if let existingDevice = await self.repository.findDeviceByIP(primaryIP),
                         existingDevice.device.hostname != "Unknown" {
                          // Use existing device's key if it has a proper hostname
                          actualDeviceKey = existingDevice.key
                      } else {
                          actualDeviceKey = capturedDeviceKey
                      }
                  } else {
                      actualDeviceKey = capturedDeviceKey
                  }

                        let existing = await self.repository.getDevice(key: actualDeviceKey)
                        let now = Date()

                         let device = await MainActor.run {
                             var device = existing ?? Device(hostname: capturedHost, ips: Set(capturedIpv4 + capturedIpv6), services: [], mac: nil, vendor: nil, deviceType: nil, modelHint: capturedModel, firstSeen: now, lastSeen: now)

                             if let m = capturedModel, device.modelHint == nil {
                                 device.modelHint = m
                             }
                             device.ips.formUnion(capturedIpv4 + capturedIpv6)
                             device.services.insert(capturedServiceInfo)
                             device.lastSeen = now // Update last seen when services are added

                             // Only log device storage for new devices or significant changes
                             if existing == nil {
                                 self.loggingCoordinator.log("DEBUG: New device discovered - key='\(actualDeviceKey)', IPs=\(device.ips)")
                             }

                             return device
                         }

                       await self.repository.updateDevice(key: actualDeviceKey, device: device)

                 // Performance optimization: batch UI updates instead of immediate updates
                 await self.scheduleUIUpdate()

                   // Now that device is stored, trigger MAC lookup for the ping targets
                   for targetIP in capturedPingTargets where Set(capturedIpv4 + capturedIpv6).contains(targetIP) {
                         // Reduced MAC lookup logging - only for local device or first lookup
                         if actualDeviceKey.contains("vdsMini") || targetIP == "192.168.1.29" || capturedPingTargets.count == 1 {
                             Task { @MainActor in
                                 self.loggingCoordinator.log("DEBUG: MAC lookup for IP='\(targetIP)' device='\(actualDeviceKey)'")
                             }
                         }
                        self.networkQueue.async { [weak self] in
                            Task { @MainActor in
                                self?.pingAndGetMAC(for: targetIP, hostname: actualDeviceKey)
              }
          }
        }

                 // Performance optimization: defer classification to avoid blocking
                 let capturedActualDeviceKey = actualDeviceKey
                 self.networkQueue.async {
                     Task {
                         do {
                             try await self.applyClassification(for: capturedActualDeviceKey)
                         } catch {
                             await MainActor.run {
                                 self.loggingCoordinator.log("Classification failed for \(capturedActualDeviceKey): \(error.localizedDescription)")
                             }
                         }
                     }
                 }
             }
         }
         loggingCoordinator.log("Resolved: \(service.name) -> \(host) :\(service.port)")
    }
    func netService(_ service: NetService, didNotResolve errorDict: [String : NSNumber]) { }

    // MARK: - ARP Table Reading (Fast)
    private func readARPTableForExistingDevices() {
        let arpTable = networkScanner.getARPTable()
        // Move ALL ARP processing to background queue to prevent UI blocking
        processingQueue.async { [weak self] in
            guard let self else { return }

            var localUpdatedCount = 0

            Task {

                for (ipString, macString) in arpTable {
                    // Check if we have a device with this IP
                    if let existingDevice = await self.repository.findDeviceByIP(ipString) {
                        var updatedDevice = existingDevice.device

                        // Only update if MAC is missing or different
                         if updatedDevice.mac == nil || updatedDevice.mac != macString {
                             updatedDevice.mac = macString
                             updatedDevice.lastSeen = Date() // Update last seen when MAC is updated from ARP

                             // Update device with MAC in background
                             await self.repository.updateDevice(key: existingDevice.key, device: updatedDevice)

                            // Log on main thread
                            if existingDevice.device.mac == nil {
                                await MainActor.run {
                                    self.loggingCoordinator.log("🔗 Updated \(existingDevice.key) with MAC \(macString)")
                                }
                            }

                            // Vendor lookup in background
                            let macForVendor = macString
                            let deviceKeyForVendor = existingDevice.key
                            Task { @MainActor in
                                do {
                                    if let vendor = try self.networkScanner.getVendor(from: macForVendor) {
                                         if var deviceToUpdate = await self.repository.getDevice(key: deviceKeyForVendor) {
                                             deviceToUpdate.vendor = vendor
                                             deviceToUpdate.lastSeen = Date() // Update last seen when vendor is updated from ARP
                                             await self.repository.updateDevice(key: deviceKeyForVendor, device: deviceToUpdate)
                                             await self.updatePublishedDevices()
                                         }
                                    }
                                } catch {
                                    // Vendor lookup failed - this is expected for many MACs
                                }
                            }
                             localUpdatedCount += 1
                         }
                     }

                     // Update UI and log results on main thread
                     await MainActor.run {
                         if localUpdatedCount > 0 {
                             self.loggingCoordinator.log("✅ ARP table scan: updated \(localUpdatedCount) devices with MAC addresses")
                         } else if !arpTable.isEmpty {
                             self.loggingCoordinator.log("ℹ️ ARP table scan: \(arpTable.count) entries found, no new MAC updates needed")
                         }
                         // Update published devices to reflect changes
                         Task {
                             await self.updatePublishedDevices()
                         }
                     }
                 }
             }
         }
     }

    // MARK: - ARP Subnet Scanning
    private func scanLocalSubnet() {
        do {
            let subnetIPs = try networkScanner.scanLocalSubnet()
             loggingCoordinator.log("ARP scanning subnet with \(subnetIPs.count) IPs")

              // Process IPs in batches to avoid overwhelming the system
              let batchSize = 10
              for batchStart in stride(from: 0, to: subnetIPs.count, by: batchSize) {
                  let batchEnd = min(batchStart + batchSize, subnetIPs.count)
                  let batch = Array(subnetIPs[batchStart..<batchEnd])

                   DispatchQueue.global().asyncAfter(deadline: .now() + Double(batchStart / batchSize) * 0.1) { [weak self] in
                       guard let self = self else { return }
                       for ip in batch {
                           // Wrap in Task with @MainActor since pingAndDiscoverDevice contains MainActor-isolated code
                           Task { @MainActor in
                               self.pingAndDiscoverDevice(at: ip)
                           }
                       }
                   }
              }
        } catch {
            loggingCoordinator.log("ARP subnet scanning failed: \(error.localizedDescription)")
            DispatchQueue.main.async { [weak self] in
                if let bonjourError = error as? BonjourScannerError {
                    self?.currentError = bonjourError
                } else {
                    self?.currentError = .unknownError(description: error.localizedDescription)
                }
            }
        }
    }





      private func pingAndDiscoverDevice(at ip: String) {
           // Reduced logging - only log successful discoveries or significant errors
           let hostname = "Unknown-\(ip)"

           // Try to discover device via network scanner
           do {
               let discovery = try networkScanner.discoverDevice(at: ip)

              Task { [weak self] in
                  guard let self else {
                      print("DEBUG: Self is nil in ARP discovery task")
                      return
                  }

                   do {
                       // Check if we already have this device
                        if let existingDevice = await self.repository.findDeviceByIP(ip) {
                            // Update existing device with MAC if not present
                            if existingDevice.device.mac == nil {
                                var updatedDevice = existingDevice.device
                                updatedDevice.mac = discovery.mac
                                updatedDevice.vendor = discovery.vendor
                                updatedDevice.lastSeen = Date() // Update last seen when MAC is found
                                await self.repository.updateDevice(key: existingDevice.key, device: updatedDevice)
                                await self.updatePublishedDevices()
                                try await self.applyClassification(for: existingDevice.key)

                                // Log successful MAC updates for existing devices
                                loggingCoordinator.log("🔗 ARP: Updated \(existingDevice.key) with MAC \(discovery.mac ?? "unknown")")
                            }
                        } else {
                            // Create new device
                            let now = Date()
                            let device = Device(hostname: hostname, ips: [ip], services: [], mac: discovery.mac, vendor: discovery.vendor, firstSeen: now, lastSeen: now)
                            await self.repository.updateDevice(key: hostname, device: device)
                            await self.updatePublishedDevices()
                            try await self.applyClassification(for: hostname)

                            // Log new device discoveries
                            loggingCoordinator.log("🆕 ARP: New device '\(hostname)' at '\(ip)' - MAC: \(discovery.mac ?? "unknown")")
                        }
                  } catch {
                      // Only log classification failures, not ARP failures
                      loggingCoordinator.log("⚠️ Classification failed for '\(hostname)': \(error.localizedDescription)")
                  }
              }
          } catch {
              // Significantly reduced logging for ARP failures - only log if it's not the expected case
              let errorDesc = error.localizedDescription
              if !errorDesc.contains("Failed to resolve ARP") && !errorDesc.contains("Device may be offline") {
                  loggingCoordinator.log("⚠️ ARP discovery error for \(ip): \(errorDesc)")
              }

              if let bonjourError = error as? BonjourScannerError {
                  #if os(iOS)
                  // Don't show error banner for ARP failures on iOS since ARP is not available
                   if case .macLookupFailed = bonjourError {
                       // Silently ignore ARP failures on iOS
                   } else {
                       DispatchQueue.main.async {
                           self.currentError = bonjourError
                       }
                   }
                   #else
                   // On macOS, only show actual ARP command failures, not parsing errors
                   if case .arpCommandFailed = bonjourError {
                       DispatchQueue.main.async {
                           self.currentError = bonjourError
                       }
                   }
                   // Other errors (like arpResolutionFailed) are logged but not shown to user
                   #endif
              }
          }
      }

     // MARK: - MAC/Vendor
      private func pingAndGetMAC(for ip: String, hostname: String) {
          guard !ip.contains(":") else {
              loggingCoordinator.log("DEBUG: Skipping MAC lookup for IPv6 address: \(ip)")
              return
          }

           // Reduced MAC lookup logging - only for local device
           if hostname.contains("vdsMini") || ip == "192.168.1.29" {
               loggingCoordinator.log("DEBUG: MAC lookup for local device '\(hostname)' at IP='\(ip)'")
           }

           // Try to get MAC address using network scanner
           do {
               if let mac = try networkScanner.getMAC(for: ip) {
                   loggingCoordinator.log("DEBUG: Found MAC '\(mac)' for hostname='\(hostname)' at IP='\(ip)'")

                   // Move ALL device operations to background queue to prevent UI blocking
                   self.processingQueue.async { [weak self] in
                       guard let self else {
                           print("DEBUG: Self is nil, aborting MAC update")
                           return
                       }

                       Task {
                           // Perform all repository operations in background
                           var deviceKey = hostname
                           var device = await self.repository.getDevice(key: deviceKey)

                           if device == nil {
                               // If not found by hostname, try to find by IP
                               if let existingDevice = await self.repository.findDeviceByIP(ip) {
                                   deviceKey = existingDevice.key
                                   device = existingDevice.device
                               }
                           }

                           guard var device = device else {
                               // Only log if this is a local device or first attempt
                               if hostname.contains("vdsMini") || ip == "192.168.1.29" {
                                   await MainActor.run {
                                       self.loggingCoordinator.log("DEBUG: Device not found for MAC update: '\(hostname)' at '\(ip)'")
                                   }
                               }
                               return
                           }

                            // Set MAC
                            device.mac = mac
                            device.lastSeen = Date() // Update last seen when MAC is updated

                           // Update device with MAC in background
                           await self.repository.updateDevice(key: deviceKey, device: device)

                           // Update UI on main thread
                           await MainActor.run {
                               self.loggingCoordinator.log("DEBUG: Updated '\(deviceKey)' with MAC '\(mac)'")
                           }

                           // Apply classification in background
                           do {
                               try await self.applyClassification(for: deviceKey)
                           } catch {
                               await MainActor.run {
                                   self.loggingCoordinator.log("Classification failed for \(deviceKey): \(error.localizedDescription)")
                               }
                           }

                           // Update published devices on main thread
                           await self.updatePublishedDevices()

                           // Vendor lookup - already in background queue
                           let macForVendor = mac
                           Task { @MainActor in
                               do {
                                   if let vendor = try self.networkScanner.getVendor(from: macForVendor) {
                                       // Update device with vendor info
                                        if var deviceToUpdate = await self.repository.getDevice(key: deviceKey) {
                                            deviceToUpdate.vendor = vendor
                                            deviceToUpdate.lastSeen = Date() // Update last seen when vendor is found
                                            await self.repository.updateDevice(key: deviceKey, device: deviceToUpdate)
                                            await self.updatePublishedDevices()
                                        }
                                   }
                               } catch {
                                   // Vendor lookup failed - this is expected for many MACs
                                   // Don't log these failures as they're normal
                               }
                           }
                       }
                   }
                   return
               } else {
                   loggingCoordinator.log("DEBUG: No MAC found for hostname='\(hostname)' at IP='\(ip)'")
               }
          } catch {
              loggingCoordinator.log("DEBUG: MAC lookup failed for IP='\(ip)': \(error.localizedDescription)")
              if let bonjourError = error as? BonjourScannerError {
                  #if os(iOS)
                  // Don't show error banner for MAC lookup failures on iOS since ARP is not available
                  if case .macLookupFailed = bonjourError {
                      // Silently ignore MAC lookup failures on iOS
                   } else {
                       DispatchQueue.main.async {
                           self.currentError = bonjourError
                       }
                   }
                   #else
                   // On macOS, only show actual ARP command failures, not parsing errors
                   if case .arpCommandFailed = bonjourError {
                       DispatchQueue.main.async {
                           self.currentError = bonjourError
                       }
                   }
                   // Other errors (like macLookupFailed) are logged but not shown to user
                   #endif
              }
          }

         // If we couldn't get MAC on macOS, try iOS fallback
         #if !os(macOS)
         Task { [weak self] in
             guard let self else { return }
             do {
                 // Try to find the device by hostname first, then by IP if that fails
                 var deviceKey = hostname
                 var device = await self.repository.getDevice(key: deviceKey)

                 if device == nil {
                     // If not found by hostname, try to find by IP
                     if let existingDevice = await self.repository.findDeviceByIP(ip) {
                         deviceKey = existingDevice.key
                         device = existingDevice.device
                     }
                 }

                 guard var device = device else {
                     self.loggingCoordinator.log("Device not found for iOS MAC update: \(hostname)")
                     return
                 }
                  device.mac = "Not available on iOS"
                  device.lastSeen = Date() // Update last seen on iOS MAC update
                  await self.repository.updateDevice(key: deviceKey, device: device)
                  await self.updatePublishedDevices()
                  try await self.applyClassification(for: deviceKey)
             } catch {
                 self.loggingCoordinator.log("iOS MAC update failed for \(hostname): \(error.localizedDescription)")
             }
         }
         #endif
     }

    // MARK: - Classification (delegated)
    func classifyDevice(hostname: String, services: Set<ServiceInfo>) async -> Classification {
        do {
            return try await classificationService.classifyDevice(hostname: hostname, services: services)
        } catch {
            loggingCoordinator.log("Classification failed for \(hostname): \(error.localizedDescription)")
            DispatchQueue.main.async { [weak self] in
                if let bonjourError = error as? BonjourScannerError {
                    self?.currentError = bonjourError
                }
            }
            // Return unknown classification as fallback
            return Classification(type: nil, confidence: .unknown, reason: "Classification failed: \(error.localizedDescription)")
        }
    }

    internal func applyClassification(for key: String) async throws {
        try await classificationService.applyClassification(for: key)
        await updatePublishedDevices()
    }

    // MARK: - Service Display Names
    func getServiceDisplayName(port: Int, type: String, name: String) -> String {
        ServiceNameFormatter.displayName(port: port, type: type, instanceName: name)
    }
}