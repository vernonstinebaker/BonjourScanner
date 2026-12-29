import Foundation

public enum LoggingService {
    public enum LogLevel: Int, CaseIterable, Sendable {
        case trace = 0
        case debug
        case info
        case warn
        case error

        // Ordering by raw value (lower = more verbose).
    }

    public actor Logger {
        private var logs: [String] = []
        private let maxSize: Int
        private let logFileURL: URL?
        private var isEnabled: Bool = true
        private var threshold: LogLevel = .info

        public init(maxSize: Int = 1000, threshold: LogLevel = .info) {
            self.maxSize = maxSize
            self.threshold = threshold
            // Create log file in Documents directory
            if let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                logFileURL = documentsDir.appendingPathComponent("bonjour_scanner_debug.log")
            } else {
                logFileURL = nil
            }
        }

        public func setThreshold(_ newValue: LogLevel) {
            threshold = newValue
        }

        public func getThreshold() -> LogLevel { threshold }

        public func log(_ message: String, level: LogLevel = .info) {
            guard isEnabled, level.rawValue >= threshold.rawValue else { return }

            let levelString = switch level {
            case .trace: "TRACE"
            case .debug: "DEBUG"
            case .info: "INFO"
            case .warn: "WARN"
            case .error: "ERROR"
            }
            let timestampedMessage = "[\(Date())][\(levelString)] \(message)"
            logs.append(timestampedMessage)
            if logs.count > maxSize {
                logs.removeFirst(logs.count - maxSize)
            }

            // Console output
            print(timestampedMessage)

            // Also write to file
            if let logFileURL {
                do {
                    let data = Data((timestampedMessage + "\n").utf8)
                    if FileManager.default.fileExists(atPath: logFileURL.path) {
                        let fileHandle = try FileHandle(forWritingTo: logFileURL)
                        fileHandle.seekToEndOfFile()
                        fileHandle.write(data)
                        fileHandle.closeFile()
                    } else {
                        try data.write(to: logFileURL)
                    }
                } catch {
                    // Silently ignore file write errors
                }
            }
        }

        public func getLogs() -> [String] { logs }

        public func replaceLogs(_ newLogs: [String]) {
            logs = Array(newLogs.suffix(maxSize))
        }

        public func clear() {
            logs.removeAll()
            if let logFileURL {
                try? FileManager.default.removeItem(at: logFileURL)
            }
        }

        public func toggleLogging() { isEnabled.toggle() }

        public func isLoggingEnabled() -> Bool { isEnabled }
    }
}
