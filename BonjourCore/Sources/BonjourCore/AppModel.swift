import Foundation
import Observation

/// AppModel directly coordinates services and exposes observable state for SwiftUI.
@MainActor
@Observable
public final class AppModel {
    private let logLevelDefaultsKey = "logLevelThreshold"
    private let servicePillMaxVisibleKey = "servicePillMaxVisible"

    // Observable state
    public var devices: [String: Device] = [:]
    public var debugLog: [String] = []
    public var isPaused: Bool = false
    public var logLevel: LoggingService.LogLevel = .info
    public var servicePillMaxVisible: Int = 10
    public var isDemoMode: Bool = false
    public var lastSyncDate: Date?
    public var isICloudAvailable: Bool { kvStore.isICloudAvailable }

    // Core components
    @ObservationIgnored let logger: LoggingService.Logger
    @ObservationIgnored let loggingCoordinator: LoggingCoordinator
    @ObservationIgnored public let deviceStore: DeviceStore
    @ObservationIgnored let classificationService: DeviceClassificationService
    @ObservationIgnored let kvStore: ICloudKeyValueStore
    @ObservationIgnored let arpService: ARPService
    @ObservationIgnored public let bonjourService: BonjourService
    @ObservationIgnored private let bonjourBrowser: BonjourBrowser
    @ObservationIgnored let snapshotStore: DeviceSnapshotStore.Store
    @ObservationIgnored let snapshotIO: SnapshotFileIO

    @ObservationIgnored var mutationStreamTask: Task<Void, Never>?
    @ObservationIgnored var iCloudNotificationTask: Task<Void, Never>?
    @ObservationIgnored var activeSubnetScanTask: Task<Void, Never>?

    public init(loadFromICloud: Bool = true, arpService: ARPService? = nil) {
        let resolvedLevel = Self.loadStoredLogLevel(key: logLevelDefaultsKey)
        logLevel = resolvedLevel
        logger = LoggingService.Logger(maxSize: 400, threshold: resolvedLevel)
        loggingCoordinator = LoggingCoordinator(logger: logger) { _ in }
        servicePillMaxVisible = Self.clampServicePillMax(
            UserDefaults.standard.value(forKey: servicePillMaxVisibleKey) as? Int ?? 10
        )

        kvStore = ICloudKeyValueStore.shared
        self.arpService = arpService ?? ARPService()
        classificationService = DeviceClassificationService(repository: nil)
        snapshotStore = DeviceSnapshotStore.Store()
        snapshotIO = snapshotStore.makeIOActor()
        lastSyncDate = kvStore.lastSyncDate

        deviceStore = DeviceStore(
            loggingCoordinator: loggingCoordinator,
            classificationService: classificationService,
            loadFromICloud: loadFromICloud
        )
        classificationService.updateDeviceStore(deviceStore)

        let browser = BonjourBrowser()
        bonjourBrowser = browser
        bonjourService = BonjourService(
            logger: logger,
            loggingCoordinator: loggingCoordinator,
            browser: browser
        )
        bonjourService.setDeviceStore(deviceStore)

        loggingCoordinator.updateDebugLogHandler { [weak self] logs in
            self?.debugLog = logs
        }

        startMutationStream()
        setupICloudSync()
    }

    private static func loadStoredLogLevel(key: String) -> LoggingService.LogLevel {
        guard
            let stored = UserDefaults.standard.value(forKey: key) as? Int,
            let level = LoggingService.LogLevel(rawValue: stored) else { return .info }
        return level
    }

    private static func clampServicePillMax(_ value: Int) -> Int {
        max(4, min(30, value))
    }

    private func startMutationStream() {
        mutationStreamTask = Task { [weak self] in
            guard let self else { return }
            var incremental: [String: Device] = deviceStore.devices
            devices = incremental
            for await mutation in deviceStore.mutationStream {
                if Task.isCancelled { break }
                Self.applyMutation(mutation, to: &incremental)
                devices = incremental
            }
        }
    }

    private static func applyMutation(_ mutation: DeviceMutation, to map: inout [String: Device]) {
        switch mutation {
        case let .create(key, device), let .update(key, device):
            map[key] = device
        case let .remove(key):
            map.removeValue(forKey: key)
        case .clear:
            map.removeAll()
        case let .classificationUpdated(key, type, confidence, reason):
            if var device = map[key] {
                device.deviceType = type
                device.deviceTypeConfidence = confidence
                device.classificationReason = reason
                map[key] = device
            }
        }
    }

    // MARK: - Commands & UI Helpers

    public func start() {
        guard !isDemoMode else { return }
        Task { await executeDiscoveryPipeline() }
    }

    public func refresh() {
        guard !isDemoMode else {
            loggingCoordinator.log("ℹ️ Refresh skipped in synthetic fixture mode", level: .info)
            return
        }
        Task { await performRefresh() }
    }

    public func saveOffline() { saveOfflineData() }

    public func togglePauseResume() {
        if isPaused { resume() } else { pause() }
    }

    public func pause() {
        isPaused = true
        cancelSubnetScan()
        bonjourService.stopDiscovery()
        loggingCoordinator.log("⏸️ Discovery paused", level: .info)
    }

    public func resume() {
        isPaused = false
        loggingCoordinator.log("▶️ Discovery resumed", level: .info)
        start()
    }

    public func setLogLevel(_ level: LoggingService.LogLevel) {
        logLevel = level
        loggingCoordinator.setThreshold(level)
        UserDefaults.standard.set(level.rawValue, forKey: logLevelDefaultsKey)
        loggingCoordinator.log("🔧 Log level set to \(level)", level: .info)
    }

    public func setServicePillMaxVisible(_ value: Int) {
        let clamped = Self.clampServicePillMax(value)
        servicePillMaxVisible = clamped
        UserDefaults.standard.set(clamped, forKey: servicePillMaxVisibleKey)
        loggingCoordinator.log("🔧 Service pill max set to \(clamped)", level: .info)
    }

    public func clearDebugLog() {
        loggingCoordinator.clearLogs()
        debugLog = []
    }

    public func toggleLogging() {
        Task { await logger.toggleLogging() }
    }

    public func clearAllData() {
        kvStore.clearDevices()
        deviceStore.clear()
        devices = [:]
        loggingCoordinator.log("🗑️ All data cleared - KV store and local devices removed", level: .info)
    }

    public func clearKVStore() {
        kvStore.clearDevices()
        loggingCoordinator.log("🗑️ KV store cleared", level: .info)
    }

    public func shutdown() {
        mutationStreamTask?.cancel()
        mutationStreamTask = nil
        iCloudNotificationTask?.cancel()
        iCloudNotificationTask = nil
        cancelSubnetScan()
        bonjourService.stopDiscovery()
        loggingCoordinator.log("🛑 AppModel shutdown invoked", level: .info)
    }
}

#if DEBUG
    extension AppModel {
        func __test_shutdown() {
            shutdown()
        }
    }
#endif
