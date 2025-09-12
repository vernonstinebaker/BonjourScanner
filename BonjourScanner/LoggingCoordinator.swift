// LoggingCoordinator.swift
// Coordinates logging between LoggingService and UI updates

import Foundation

/// Coordinates logging operations between the logging service and UI updates
class LoggingCoordinator {
    private let logger: LoggingService.Logger
    private var debugLog: [String] = []
    private var debugLogUpdateHandler: ([String]) -> Void

    // Performance optimization: throttle UI updates to prevent overwhelming the main thread
    private var lastUIUpdateTime: Date = .distantPast
    private let uiUpdateThrottleInterval: TimeInterval = 0.1 // 100ms minimum between UI updates
    private var pendingUIUpdate: DispatchWorkItem?

    init(logger: LoggingService.Logger, debugLogUpdateHandler: @escaping ([String]) -> Void) {
        self.logger = logger
        self.debugLogUpdateHandler = debugLogUpdateHandler
    }

    /// Updates the debug log update handler
    func updateDebugLogHandler(_ handler: @escaping ([String]) -> Void) {
        self.debugLogUpdateHandler = handler
    }

    /// Logs a message and updates the debug log
    func log(_ message: String) {
        let timestamp = String(format: "%0.3f", Date().timeIntervalSince1970)
        let line = "[\(timestamp)] \(message)"
        print(line)

        Task {
            await logger.log(line)
            let logs = await logger.getLogs()
            await MainActor.run {
                self.debugLog = logs
                self.scheduleThrottledUIUpdate(logs)
            }
        }
    }

    /// Schedules a throttled UI update to prevent overwhelming the main thread
    private func scheduleThrottledUIUpdate(_ logs: [String]) {
        // Cancel any pending update
        pendingUIUpdate?.cancel()

        let now = Date()
        let timeSinceLastUpdate = now.timeIntervalSince(lastUIUpdateTime)

        if timeSinceLastUpdate >= uiUpdateThrottleInterval {
            // Update immediately if enough time has passed
            lastUIUpdateTime = now
            debugLogUpdateHandler(logs)
        } else {
            // Schedule delayed update
            let workItem = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.lastUIUpdateTime = Date()
                self.debugLogUpdateHandler(logs)
            }

            pendingUIUpdate = workItem
            DispatchQueue.main.asyncAfter(
                deadline: .now() + (uiUpdateThrottleInterval - timeSinceLastUpdate),
                execute: workItem
            )
        }
    }

    /// Gets the current debug logs
    func getDebugLogs() -> [String] {
        debugLog
    }
}