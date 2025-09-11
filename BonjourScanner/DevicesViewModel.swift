import Foundation
import Combine

class DevicesViewModel: ObservableObject {
    @Published var scanner: BonjourScanner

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

    // Performance optimization: cache filtered results
    private var cachedFilteredDevices: [String: Device]?
    private var cachedFilteredKeys: [String]?
    private var cacheInvalidationToken: UUID?
    private var cacheInvalidationWorkItem: DispatchWorkItem?

    private let iCloudStore = ICloudKeyValueStore.shared
    private let localStorageKey = "localDevices"

    init(scanner: BonjourScanner) {
        self.scanner = scanner
        self.iCloudAvailable = iCloudStore.isICloudAvailable
        self.lastSyncDate = iCloudStore.lastSyncDate

        // Performance optimization: observe device changes with debounced cache invalidation
        scanner.objectWillChange
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.scheduleCacheInvalidation()
            }.store(in: &cancellables)

        // Observe device changes to save offline data
        scanner.$devices.sink { [weak self] devices in
            DispatchQueue.main.async {
                if !devices.isEmpty {
                    self?.isOfflineMode = false // Exit offline mode when live devices are found
                    self?.saveOfflineData()
                }
            }
        }.store(in: &cancellables)

        // Observe iCloud changes
        NotificationCenter.default.publisher(for: .iCloudDevicesDidChange)
            .sink { [weak self] _ in
                self?.handleICloudSync()
            }
            .store(in: &cancellables)

        // Load offline data if available
        loadOfflineData()
    }

    private var cancellables = Set<AnyCancellable>()

    // MARK: - Data Access
    var devices: [String: Device] { scanner.devices }

    // Performance optimization: invalidate cache when filters change
    private func invalidateCache() {
        cachedFilteredDevices = nil
        cachedFilteredKeys = nil
        cachedDeviceTypes = nil
        cachedVendors = nil
        cacheInvalidationToken = UUID()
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

        var result = devices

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
                let ip1 = device1.ips.sorted().first ?? ""
                let ip2 = device2.ips.sorted().first ?? ""
                comparison = ip1 < ip2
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

    var onlineCount: Int { devices.values.filter { !$0.ips.isEmpty }.count }
    var filteredOnlineCount: Int { filteredDevices.values.filter { !$0.ips.isEmpty }.count }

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
        let devices = scanner.devices

        // Save to iCloud if available
        if iCloudAvailable {
            iCloudStore.saveDevices(devices)
            lastSyncDate = Date()
        }

        // Always save to local storage as fallback
        saveToLocalStorage(devices)
    }

    /// Loads devices from offline storage
    func loadOfflineData() {
        var loadedDevices: [String: Device]?

        // Try iCloud first
        if iCloudAvailable {
            loadedDevices = iCloudStore.loadDevices()
        }

        // Fallback to local storage
        if loadedDevices == nil {
            loadedDevices = loadFromLocalStorage()
        }

        // If we have offline data and scanner has no devices, use offline data
        if loadedDevices != nil && scanner.devices.isEmpty {
            isOfflineMode = true
            // Note: We don't directly set scanner.devices here as it's managed by BonjourScanner
            // Instead, we'll use this data when needed
        }
    }

    /// Handles iCloud sync changes
    private func handleICloudSync() {
        guard iCloudAvailable else { return }

        if iCloudStore.loadDevices() != nil {
            // Merge iCloud data with current devices
            // For now, we'll update the last sync date
            DispatchQueue.main.async { [weak self] in
                self?.lastSyncDate = self?.iCloudStore.lastSyncDate
            }
        }
    }

    /// Gets offline devices for display when no network devices are available
    var offlineDevices: [String: Device] {
        if iCloudAvailable {
            return iCloudStore.loadDevices() ?? [:]
        } else {
            return loadFromLocalStorage() ?? [:]
        }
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

    // MARK: - Actions
    func clearFilters() {
        searchText = ""
        selectedDeviceType = nil
        selectedVendor = nil
        sortOption = .hostname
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