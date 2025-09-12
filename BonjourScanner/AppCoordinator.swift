import Foundation
import Combine

/// Main application coordinator that manages the device discovery pipeline
class AppCoordinator: ObservableObject {
    @Published var deviceStore: DeviceStore
    @Published var debugLog: [String] = []
    @Published var isPaused: Bool = false
    @Published var currentError: BonjourScannerError? = nil

    private let serviceOrchestrator: ServiceOrchestrator
    let loggingCoordinator: LoggingCoordinator
    private var cancellables = Set<AnyCancellable>()

    init() {
        // Create core components
        let repository = DeviceRepository.Repository()
        let logger = LoggingService.Logger(maxSize: 400)
        let arpService = ARPService()
        let kvStore = ICloudKeyValueStore.shared

        // Create logging coordinator with temporary handler
        loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }

        // Create device store
        deviceStore = DeviceStore(repository: repository, loggingCoordinator: loggingCoordinator)

        // Create Bonjour service
        let bonjourService = BonjourService(
            logger: logger,
            arpService: arpService,
            loggingCoordinator: loggingCoordinator
        )

        // Create service orchestrator
        serviceOrchestrator = ServiceOrchestrator(
            kvStore: kvStore,
            arpService: arpService,
            bonjourService: bonjourService,
            loggingCoordinator: loggingCoordinator
        )

        // Set device store in both services
        bonjourService.setDeviceStore(deviceStore)
        serviceOrchestrator.setDeviceStore(deviceStore)

        // Update logging coordinator with proper handler now that all components are initialized
        loggingCoordinator.updateDebugLogHandler { [weak self] logs in
            self?.debugLog = logs
        }

        // Setup bindings after all components are initialized
        setupBindings()

        // Start discovery pipeline automatically when app launches
        Task {
            await serviceOrchestrator.executeDiscoveryPipeline()
        }

        // Start periodic status monitoring
        startStatusMonitoring()
    }

    private func setupBindings() {
        // Bind device store changes to trigger offline saves
        deviceStore.$devices
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.serviceOrchestrator.saveOfflineData()
            }
            .store(in: &cancellables)
    }

    private func startStatusMonitoring() {
        // Monitor discovery status every 10 seconds
        let statusTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                let deviceCount = self.deviceStore.devices.count
                let bonjourStatus = self.serviceOrchestrator.getBonjourStatus()
                self.loggingCoordinator.log("📊 Status: \(deviceCount) devices, \(bonjourStatus)")
            }
        }
        // Store timer to keep it alive
        cancellables.insert(AnyCancellable { statusTimer.invalidate() })
    }

    // MARK: - Public Control Methods

    /// Refreshes the device discovery pipeline
    func refresh() {
        Task {
            await serviceOrchestrator.executeDiscoveryPipeline()
        }
    }

    /// Toggles pause/resume state
    func togglePauseResume() {
        if isPaused {
            // Resume
            isPaused = false
            Task {
                await serviceOrchestrator.executeDiscoveryPipeline()
            }
        } else {
            // Pause
            isPaused = true
        }
    }

    // MARK: - Public Interface

    /// Starts the device discovery pipeline
    func startDiscovery() {
        Task {
            await serviceOrchestrator.executeDiscoveryPipeline()
        }
    }

    /// Pauses device discovery
    func pauseDiscovery() {
        // Implementation will update isPaused state
        loggingCoordinator.log("Discovery paused")
    }

    /// Resumes device discovery
    func resumeDiscovery() {
        // Implementation will update isPaused state
        loggingCoordinator.log("Discovery resumed")
        startDiscovery()
    }

    /// Refreshes the discovery pipeline
    func refreshDiscovery() async {
        await serviceOrchestrator.refresh()
    }

    /// Saves current device data to offline storage
    func saveOfflineData() {
        serviceOrchestrator.saveOfflineData()
    }

    /// Gets a device by key
    func getDevice(_ key: String) async -> Device? {
        await deviceStore.getDevice(key: key)
    }

    /// Updates a device
    func updateDevice(_ key: String, device: Device) async {
        await deviceStore.updateDevice(key: key, device: device)
    }

    /// Removes a device
    func removeDevice(_ key: String) async {
        await deviceStore.removeDevice(key: key)
    }

    /// Clears all devices
    func clearDevices() async {
        await deviceStore.clear()
    }

    /// Clears both local device store and iCloud KV store
    func clearAllData() async {
        // Clear iCloud KV store
        let kvStore = ICloudKeyValueStore.shared
        kvStore.clearDevices()

        // Clear local device store
        await deviceStore.clear()

        // Log the action
        loggingCoordinator.log("🗑️ All data cleared - KV store and local devices removed")
    }
}