import Foundation
import Combine

class DevicesViewModel: ObservableObject {
    @Published var deviceStore: DeviceStore

    // Search and filter state
    @Published var searchText = ""
    @Published var selectedDeviceType: String?
    @Published var selectedVendor: String?
    @Published var sortOption: SortOption = .ipAddress
    @Published var sortAscending = true

    // Offline mode properties
    @Published var isOfflineMode = false
    @Published var lastSyncDate: Date?
    @Published var iCloudAvailable = false
    @Published var isSaving = false

    // Performance optimization: cache filtered results
    private var cachedFilteredDevices: [String: Device]?
    private var cachedFilteredKeys: [String]?
    private var cacheInvalidationToken: UUID?
    private var cacheInvalidationWorkItem: DispatchWorkItem?

    private let iCloudStore = ICloudKeyValueStore.shared
    private var currentNetwork: String?
    private var localStorageKey: String { "localDevices-\(currentNetwork ?? "unknown")" }
    private var cancellables = Set<AnyCancellable>()

    init(deviceStore: DeviceStore) {
        self.deviceStore = deviceStore
        self.iCloudAvailable = iCloudStore.isICloudAvailable
        self.lastSyncDate = iCloudStore.lastSyncDate

        setupDeviceStoreObservation()

        // Set initial network if available
        Task {
            await setupNetworkDetection()
        }
    }

    private func setupDeviceStoreObservation() {
        // Observe device store changes to invalidate cache
        deviceStore.$devices
            .sink { [weak self] _ in
                self?.invalidateCache()
            }
            .store(in: &cancellables)
    }

    func updateDeviceStore(_ newDeviceStore: DeviceStore) {
        // Cancel existing observation
        cancellables.removeAll()

        // Update device store
        self.deviceStore = newDeviceStore

        // Re-setup observation
        setupDeviceStoreObservation()

        // Invalidate cache to refresh data
        invalidateCache()
    }

    private func setupNetworkDetection() async {
        // Get network info from ARP service
        let arpService = ARPService()
        do {
            if let primaryIP = try arpService.getLocalIP(),
               let network = getNetworkFromIP(primaryIP) {
                currentNetwork = network
                iCloudStore.setNetwork(network)
                print("DEBUG: Network set to: \(network)")

                // Load offline data if available
                if offlineDataExists() {
                    await loadOfflineData()
                }
            }
        } catch {
            print("DEBUG: Failed to detect network: \(error)")
        }

        // Performance optimization: observe device changes with debounced cache invalidation
        deviceStore.objectWillChange
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.scheduleCacheInvalidation()
            }.store(in: &cancellables)

        // Observe device changes to update offline mode
        deviceStore.$devices.sink { [weak self] devices in
            DispatchQueue.main.async {
                if !devices.isEmpty {
                    self?.isOfflineMode = false
                } else if !(self?.offlineDevices.isEmpty ?? true) {
                    self?.isOfflineMode = true
                }
            }
        }.store(in: &cancellables)

        // Periodic save to offline storage
        let saveTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.saveOfflineData()
            }
        }
        // Store timer to keep it alive
        cancellables.insert(AnyCancellable { saveTimer.invalidate() })

        // Observe iCloud changes
        NotificationCenter.default.publisher(for: .iCloudDevicesDidChange)
            .sink { [weak self] _ in
                self?.handleICloudSync()
            }
            .store(in: &cancellables)
    }

    // MARK: - Data Access
    var devices: [String: Device] { deviceStore.devices }

    // Performance optimization: invalidate cache when filters change
    private func invalidateCache() {
        cachedFilteredDevices = nil
        cachedFilteredKeys = nil
        cachedDeviceTypes = nil
        cachedVendors = nil
        cacheInvalidationToken = UUID()
    }

    // MARK: - Effective Devices (handles offline mode)
    private var effectiveDevices: [String: Device] {
        if devices.isEmpty && !offlineDevices.isEmpty {
            return offlineDevices
        } else {
            return devices
        }
    }

    // Performance optimization: debounced cache invalidation
    private func scheduleCacheInvalidation() {
        cacheInvalidationWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            self?.invalidateCache()
        }

        cacheInvalidationWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: workItem)
    }

    // MARK: - Filtering and Search
    var filteredDevices: [String: Device] {
        if let cached = cachedFilteredDevices {
            return cached
        }

        var result = effectiveDevices

        // Performance optimization: early return for empty search
        if !searchText.isEmpty {
            let query = searchText.lowercased()
            result = result.filter { key, device in
                // Performance optimization: check most common fields first
                if device.hostname.lowercased().contains(query) { return true }
                if device.ips.contains(where: { $0.lowercased().contains(query) }) { return true }
                if device.mac?.lowercased().contains(query) == true { return true }
                if device.vendor?.lowercased().contains(query) == true { return true }
                if device.deviceType?.lowercased().contains(query) == true { return true }

                // Performance optimization: limit service search to avoid excessive computation
                return device.services.prefix(5).contains { service in
                    service.displayName.lowercased().contains(query) ||
                    service.name.lowercased().contains(query) ||
                    service.type.lowercased().contains(query) ||
                    String(service.port).contains(query)
                }
            }
        }

        // Apply device type filter
        if let deviceType = selectedDeviceType {
            result = result.filter { $0.value.deviceType == deviceType }
        }

        // Apply vendor filter
        if let vendor = selectedVendor {
            result = result.filter { $0.value.vendor == vendor }
        }

        cachedFilteredDevices = result
        return result
    }

    var filteredKeys: [String] {
        if let cached = cachedFilteredKeys {
            return cached
        }

        let keys = Array(filteredDevices.keys)

        let sortedKeys = keys.sorted { key1, key2 in
            let device1 = filteredDevices[key1]!
            let device2 = filteredDevices[key2]!

            let comparison: Bool
            switch sortOption {
            case .hostname:
                comparison = device1.hostname < device2.hostname
            case .deviceType:
                let type1 = device1.deviceType ?? ""
                let type2 = device2.deviceType ?? ""
                comparison = type1 < type2
            case .vendor:
                let vendor1 = device1.vendor ?? ""
                let vendor2 = device2.vendor ?? ""
                comparison = vendor1 < vendor2
            case .ipAddress:
                let ip1 = getPrimaryIPForSorting(device1)
                let ip2 = getPrimaryIPForSorting(device2)
                comparison = compareIPs(ip1, ip2)
            case .lastSeen:
                // For now, use hostname as proxy for last seen
                comparison = device1.hostname < device2.hostname
            }

            return sortAscending ? comparison : !comparison
        }

        cachedFilteredKeys = sortedKeys
        return sortedKeys
    }

    // MARK: - Filter Options
    private var cachedDeviceTypes: [String]?
    private var cachedVendors: [String]?

    var availableDeviceTypes: [String] {
        if let cached = cachedDeviceTypes {
            return cached
        }
        let types = Set(devices.values.compactMap { $0.deviceType }).sorted()
        cachedDeviceTypes = types
        return types
    }

    var availableVendors: [String] {
        if let cached = cachedVendors {
            return cached
        }
        let vendors = Set(devices.values.compactMap { $0.vendor }).sorted()
        cachedVendors = vendors
        return vendors
    }

    // MARK: - Counts
    var deviceCount: Int { devices.count }
    var filteredDeviceCount: Int { filteredDevices.count }

    var onlineCount: Int { devices.values.filter { $0.isOnline }.count }
    var filteredOnlineCount: Int { filteredDevices.values.filter { $0.isOnline }.count }

    var serviceCount: Int {
        devices.values.reduce(0) { partial, device in
            let uniqueNames = Set(device.services.map { $0.displayName })
            return partial + uniqueNames.count
        }
    }

    var filteredServiceCount: Int {
        filteredDevices.values.reduce(0) { partial, device in
            let uniqueNames = Set(device.services.map { $0.displayName })
            return partial + uniqueNames.count
        }
    }

    // MARK: - Device Type Distribution
    var deviceTypeCounts: [(type: String, count: Int)] {
        let grouped = Dictionary(grouping: devices.values) { $0.deviceType ?? "Unknown" }
        return grouped.map { (type: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }
    }

    // MARK: - Vendor Distribution
    var vendorCounts: [(vendor: String, count: Int)] {
        let grouped = Dictionary(grouping: devices.values) { $0.vendor ?? "Unknown" }
        return grouped.map { (vendor: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }
    }

    // MARK: - Offline Mode

    /// Saves current devices to offline storage (iCloud + local)
    func saveOfflineData() {
        isSaving = true
        Task {
            defer { isSaving = false }
            // Save devices directly to iCloud store
            let currentDevices = await deviceStore.getDevices()
            iCloudStore.saveDevices(currentDevices)
            // Update last sync date after saving
            lastSyncDate = iCloudStore.lastSyncDate
        }
    }

    /// Checks if offline data exists without loading it
    private func offlineDataExists() -> Bool {
        // Ensure network is set for proper key lookup
        if let network = currentNetwork {
            iCloudStore.setNetwork(network)
        }

        // Check iCloud first (without loading data)
        if iCloudAvailable && iCloudStore.devicesExist() {
            print("DEBUG: Found offline data in iCloud for network: \(currentNetwork ?? "unknown")")
            return true
        }

        // Check local storage
        if UserDefaults.standard.data(forKey: localStorageKey) != nil {
            print("DEBUG: Found offline data in local storage for network: \(currentNetwork ?? "unknown")")
            return true
        }

        print("DEBUG: No offline data found for network: \(currentNetwork ?? "unknown")")
        return false
    }

    /// Loads devices from offline storage and merges with live data
    func loadOfflineData() async {
        print("DEBUG: Loading offline data for network: \(currentNetwork ?? "unknown")")
        var loadedDevices: [String: Device]?

        // Try iCloud first
        if iCloudAvailable {
            print("DEBUG: iCloud available, attempting to load devices")
            loadedDevices = iCloudStore.loadDevices()
            if loadedDevices != nil {
                print("DEBUG: Successfully loaded \(loadedDevices?.count ?? 0) devices from iCloud")
            } else {
                print("DEBUG: No devices found in iCloud")
            }
        } else {
            print("DEBUG: iCloud not available")
        }

        // Fallback to local storage
        if loadedDevices == nil {
            print("DEBUG: Falling back to local storage")
            loadedDevices = loadFromLocalStorage()
            if loadedDevices != nil {
                print("DEBUG: Successfully loaded \(loadedDevices?.count ?? 0) devices from local storage")
            } else {
                print("DEBUG: No devices found in local storage")
            }
        }

        // If we have offline data, merge it with live devices
        if let loadedDevices = loadedDevices {
            print("DEBUG: Merging \(loadedDevices.count) offline devices with live data")
            await deviceStore.mergeOfflineDevices(loadedDevices)
            print("DEBUG: Offline data merge completed")
        } else {
            print("DEBUG: No offline data to merge")
        }
    }

    /// Attempts to load offline data from any available network key
    private func loadOfflineDataFromAnyNetwork() async {
        print("DEBUG: Attempting to load offline data from any network")

        // Try iCloud with different network keys
        if iCloudAvailable {
            let possibleNetworks = ["192.168.1", "192.168.0", "10.0.0", "172.16.0", "unknown"]
            for network in possibleNetworks {
                iCloudStore.setNetwork(network)
                if let devices = iCloudStore.loadDevices() {
                    print("DEBUG: Found offline data with network key: \(network)")
                    await deviceStore.mergeOfflineDevices(devices)
                    // Update current network to the one that worked
                    currentNetwork = network
                    return
                }
            }
        }

        // Try local storage with different keys
        let possibleKeys = ["localDevices-192.168.1", "localDevices-192.168.0", "localDevices-10.0.0", "localDevices-172.16.0", "localDevices-unknown"]
        for key in possibleKeys {
            if let data = UserDefaults.standard.data(forKey: key),
               let devices = try? JSONDecoder().decode([String: Device].self, from: data) {
                print("DEBUG: Found offline data in local storage with key: \(key)")
                await deviceStore.mergeOfflineDevices(devices)
                return
            }
        }

        print("DEBUG: No offline data found with any network key")
    }

    /// Handles iCloud sync changes
    private func handleICloudSync() {
        guard iCloudAvailable else { return }

        if let loaded = iCloudStore.loadDevices() {
            Task { [weak self] in
                await self?.deviceStore.mergeOfflineDevices(loaded)
                DispatchQueue.main.async { [weak self] in
                    self?.lastSyncDate = self?.iCloudStore.lastSyncDate
                }
            }
        }
    }

    /// Gets offline devices for display when no network devices are available
    var offlineDevices: [String: Device] {
        var loadedDevices: [String: Device]?

        if iCloudAvailable {
            loadedDevices = iCloudStore.loadDevices()
        }

        if loadedDevices == nil {
            loadedDevices = loadFromLocalStorage()
        }

        return loadedDevices ?? [:]
    }

    // MARK: - Local Storage Helpers

    private func saveToLocalStorage(_ devices: [String: Device]) {
        do {
            let data = try JSONEncoder().encode(devices)
            UserDefaults.standard.set(data, forKey: localStorageKey)
        } catch {
            print("Failed to save to local storage: \(error)")
        }
    }

    private func loadFromLocalStorage() -> [String: Device]? {
        guard let data = UserDefaults.standard.data(forKey: localStorageKey) else { return nil }
        do {
            return try JSONDecoder().decode([String: Device].self, from: data)
        } catch {
            print("Failed to load from local storage: \(error)")
            return nil
        }
    }

    private func getNetworkFromIP(_ ip: String) -> String? {
        let components = ip.split(separator: ".")
        if components.count >= 3 {
            return "\(components[0]).\(components[1]).\(components[2])"
        }
        return nil
    }

    private func compareIPs(_ ip1: String, _ ip2: String) -> Bool {
        let parts1 = ip1.split(separator: ".").compactMap { Int($0) }
        let parts2 = ip2.split(separator: ".").compactMap { Int($0) }
        for (p1, p2) in zip(parts1, parts2) {
            if p1 != p2 {
                return p1 < p2
            }
        }
        return parts1.count < parts2.count
    }

    private func sortIPsNumerically(_ ips: Set<String>) -> [String] {
        return ips.sorted { ip1, ip2 in
            compareIPs(ip1, ip2)
        }
    }

    /// Gets the primary IP address for sorting, prioritizing private network IPs
    private func getPrimaryIPForSorting(_ device: Device) -> String {
        let ipv4Addresses = device.ips.filter { !$0.contains(":") }

        // Prioritize private network IPs in this order:
        // 1. 192.168.x.x (most common home networks)
        // 2. 10.x.x.x (private networks)
        // 3. 172.16-31.x.x (private networks)
        // 4. Other IPs
        let prioritizedIPs = ipv4Addresses.sorted { ip1, ip2 in
            let priority1 = getIPSortPriority(ip1)
            let priority2 = getIPSortPriority(ip2)
            if priority1 != priority2 {
                return priority1 > priority2 // Higher priority first
            }
            return compareIPs(ip1, ip2) // Same priority, sort numerically
        }

        return prioritizedIPs.first ?? device.ips.sorted().first ?? ""
    }

    /// Gets sort priority for IP addresses (higher number = higher priority)
    private func getIPSortPriority(_ ip: String) -> Int {
        if ip.hasPrefix("192.168.") {
            return 3 // Home networks - highest priority
        } else if ip.hasPrefix("10.") {
            return 2 // Private networks
        } else if ip.hasPrefix("172.") {
            let components = ip.split(separator: ".")
            if components.count >= 2, let secondOctet = Int(components[1]) {
                if secondOctet >= 16 && secondOctet <= 31 {
                    return 2 // Private networks (172.16-31.x.x)
                }
            }
            return 1 // Other 172.x.x.x
        } else if ip.hasPrefix("127.") {
            return 0 // Localhost - lowest priority
        } else if ip.hasPrefix("169.254.") {
            return 0 // Link-local - lowest priority
        } else {
            return 1 // Other IPs
        }
    }

    // MARK: - Actions
    func clearFilters() {
        searchText = ""
        selectedDeviceType = nil
        selectedVendor = nil
        // Keep current sort option, don't reset to hostname
        // sortOption = .hostname
        sortAscending = true
    }

    func toggleSort() {
        sortAscending.toggle()
    }

    // MARK: - Sort Options
    enum SortOption: String, CaseIterable {
        case hostname = "Hostname"
        case deviceType = "Device Type"
        case vendor = "Vendor"
        case ipAddress = "IP Address"
        case lastSeen = "Last Seen"
    }
}