import Foundation

struct LoggingService {
    enum LogLevel: Int, CaseIterable, Sendable {
        case trace = 0
        case debug
        case info
        case warn
        case error

        // Ordering by raw value (lower = more verbose).


    }

    actor Logger {
        private var logs: [String] = []
        private let maxSize: Int
        private let logFileURL: URL?
        private var isEnabled: Bool = true
        private var threshold: LogLevel = .info

        init(maxSize: Int = 1000, threshold: LogLevel = .info) {
            self.maxSize = maxSize
            self.threshold = threshold
            // Create log file in Documents directory
            if let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                self.logFileURL = documentsDir.appendingPathComponent("bonjour_scanner_debug.log")
            } else {
                self.logFileURL = nil
            }
        }

        func setThreshold(_ newValue: LogLevel) {
            threshold = newValue
        }

        func getThreshold() -> LogLevel { threshold }

        func log(_ message: String, level: LogLevel = .info) {
            guard isEnabled, level.rawValue >= threshold.rawValue else { return }

            let levelString: String
            switch level {
            case .trace: levelString = "TRACE"
            case .debug: levelString = "DEBUG"
            case .info: levelString = "INFO"
            case .warn: levelString = "WARN"
            case .error: levelString = "ERROR"
            }
            let timestampedMessage = "[\(Date())][\(levelString)] \(message)"
            logs.append(timestampedMessage)
            if logs.count > maxSize {
                logs.removeFirst(logs.count - maxSize)
            }

            // Console output
            print(timestampedMessage)

            // Also write to file
            if let logFileURL = logFileURL {
                do {
                    let data = (timestampedMessage + "\n").data(using: .utf8)!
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

        func getLogs() -> [String] { logs }

        func clear() {
            logs.removeAll()
            if let logFileURL = logFileURL {
                try? FileManager.default.removeItem(at: logFileURL)
            }
        }

        func toggleLogging() { isEnabled.toggle() }

        func isLoggingEnabled() -> Bool { isEnabled }
    }
}
