// LoggingCoordinator.swift
// Coordinates logging between LoggingService and UI updates

import Foundation

/// Coordinates logging operations between the logging service and UI updates
@MainActor
public class LoggingCoordinator {
    private let logger: LoggingService.Logger
    private var debugLog: [String] = []
    private var debugLogUpdateHandler: ([String]) -> Void

    // Performance optimization: throttle UI updates to prevent overwhelming the main thread
    private var lastUIUpdateTime: Date = .distantPast
    private let uiUpdateThrottleInterval: TimeInterval = 0.1 // 100ms minimum between UI updates
    private var pendingUIUpdate: DispatchWorkItem?

    public init(logger: LoggingService.Logger, debugLogUpdateHandler: @escaping ([String]) -> Void) {
        self.logger = logger
        self.debugLogUpdateHandler = debugLogUpdateHandler
    }

    /// Updates the debug log update handler
    public func updateDebugLogHandler(_ handler: @escaping ([String]) -> Void) {
        debugLogUpdateHandler = handler
    }

    /// Logs a message (default level .info)
    public func log(_ message: String, level: LoggingService.LogLevel = .info) {
        let timestamp = String(format: "%0.3f", Date().timeIntervalSince1970)
        let line = "[ts:\(timestamp)] \(message)"

        Task {
            await logger.log(line, level: level)
            let logs = await logger.getLogs()
            await MainActor.run {
                self.debugLog = logs
                self.scheduleThrottledUIUpdate(logs)
            }
        }
    }

    /// Adjust log level threshold
    public func setThreshold(_ level: LoggingService.LogLevel) {
        Task { await logger.setThreshold(level) }
    }

    public func getThreshold(completion: @escaping (LoggingService.LogLevel) -> Void) {
        Task { let t = await logger.getThreshold()
            completion(t)
        }
    }

    /// Schedules a throttled UI update to prevent overwhelming the main thread
    private func scheduleThrottledUIUpdate(_ logs: [String]) {
        pendingUIUpdate?.cancel()
        let now = Date()
        let timeSinceLastUpdate = now.timeIntervalSince(lastUIUpdateTime)
        if timeSinceLastUpdate >= uiUpdateThrottleInterval {
            lastUIUpdateTime = now
            debugLogUpdateHandler(logs)
        } else {
            let workItem = DispatchWorkItem { [weak self] in
                guard let self else { return }
                lastUIUpdateTime = Date()
                debugLogUpdateHandler(logs)
            }
            pendingUIUpdate = workItem
            DispatchQueue.main.asyncAfter(
                deadline: .now() + (uiUpdateThrottleInterval - timeSinceLastUpdate),
                execute: workItem
            )
        }
    }

    /// Gets the current debug logs
    public func getDebugLogs() -> [String] { debugLog }

    /// Replaces debug logs in memory and notifies UI immediately (used for synthetic fixtures).
    public func setDebugLogs(_ logs: [String]) {
        pendingUIUpdate?.cancel()
        debugLog = logs
        lastUIUpdateTime = Date()
        debugLogUpdateHandler(logs)
        Task { await logger.replaceLogs(logs) }
    }

    /// Clears buffered and persisted debug logs.
    public func clearLogs() {
        pendingUIUpdate?.cancel()
        debugLog.removeAll()
        lastUIUpdateTime = Date()
        debugLogUpdateHandler([])
        Task { await logger.clear() }
    }
}
