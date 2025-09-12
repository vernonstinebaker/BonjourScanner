#if LEGACY_COORDINATORS
import Foundation
import Combine

/// DEPRECATED: AppCoordinator has been superseded by AppModel which now directly coordinates services.
/// This file remains in the repository for reference during transition.
@available(*, deprecated, message: "Use AppModel instead; AppCoordinator is no longer used.")
class AppCoordinator: ObservableObject {
    @Published var deviceStore: DeviceStore
    @Published var debugLog: [String] = []
    @Published var isPaused: Bool = false

    private let serviceOrchestrator: ServiceOrchestrator
    private let classificationService: DeviceClassificationService
    let loggingCoordinator: LoggingCoordinator
    private var cancellables = Set<AnyCancellable>()

    init() {
        // Create core components
        let logger = LoggingService.Logger(maxSize: 400)
        let arpService = ARPService()
        let kvStore = ICloudKeyValueStore.shared

        // Create logging coordinator with temporary handler
        loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }

        // Create classification service (will be updated after device store creation)
        classificationService = DeviceClassificationService(repository: nil)

        // Create device store
        deviceStore = DeviceStore(loggingCoordinator: loggingCoordinator, classificationService: classificationService)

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

        // Update classification service with device store reference (after all properties are initialized)
        classificationService.updateDeviceStore(deviceStore)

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

        // Device loading is now handled in DeviceStore.init() following the recommended pattern
        loggingCoordinator.log("📥 Device loading delegated to DeviceStore.init()")
    }

    private func setupBindings() {
        // Persistence strategy:
        // - Load from iCloud on app launch (with synchronize)
        // - Modify in-memory data during usage
        // - User-initiated saves via UI button
        // - Auto-save every 30 minutes (reduced frequency to avoid throttling)
        // - Save on app exit/background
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

    /// Refreshes device status (re-scans ARP + pings, doesn't reload offline data)
    func refresh() {
        Task {
            await serviceOrchestrator.performRefresh()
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
        print("DEBUG: AppCoordinator.saveOfflineData() - Triggered by scene phase change")
        loggingCoordinator.log("💾 AppCoordinator: Saving offline data on app exit/background")
        serviceOrchestrator.saveOfflineData()
    }

    /// Gets a device by key
    func getDevice(_ key: String) -> Device? {
        deviceStore.getDevice(key: key)
    }

    /// Updates a device
    func updateDevice(_ key: String, device: Device) {
        deviceStore.updateDevice(key: key, device: device)
    }

    /// Removes a device
    func removeDevice(_ key: String) {
        deviceStore.removeDevice(key: key)
    }

    /// Clears all devices
    func clearDevices() {
        deviceStore.clear()
    }

    /// Clears both local device store and iCloud KV store
    func clearAllData() {
        // Clear iCloud KV store
        let kvStore = ICloudKeyValueStore.shared
        kvStore.clearDevices()

        // Clear local device store
        deviceStore.clear()

        // Log the action
        loggingCoordinator.log("🗑️ All data cleared - KV store and local devices removed")
    }
}
#endif
