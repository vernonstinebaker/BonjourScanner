// LoggingCoordinator.swift
// Coordinates logging between LoggingService and UI updates

import Foundation

/// Coordinates logging operations between the logging service and UI updates
class LoggingCoordinator {
    private let logger: LoggingService.Logger
    private var debugLog: [String] = []
    private let debugLogUpdateHandler: ([String]) -> Void

    init(logger: LoggingService.Logger, debugLogUpdateHandler: @escaping ([String]) -> Void) {
        self.logger = logger
        self.debugLogUpdateHandler = debugLogUpdateHandler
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
                self.debugLogUpdateHandler(logs)
            }
        }
    }

    /// Gets the current debug logs
    func getDebugLogs() -> [String] {
        debugLog
    }
}