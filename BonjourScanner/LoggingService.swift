import Foundation

struct LoggingService {
    actor Logger {
        private var logs: [String] = []
        private let maxSize: Int
        private let logFileURL: URL?
        private var isEnabled: Bool = true

        init(maxSize: Int = 1000) {
            self.maxSize = maxSize
            // Create log file in Documents directory
            if let documentsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                self.logFileURL = documentsDir.appendingPathComponent("bonjour_scanner_debug.log")
            } else {
                self.logFileURL = nil
            }
        }

        func log(_ message: String) {
            guard isEnabled else { return }

            let timestampedMessage = "[\(Date())] \(message)"
            logs.append(timestampedMessage)
            if logs.count > maxSize {
                logs.removeFirst(logs.count - maxSize)
            }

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
                    // Log file write failed - silently ignore to avoid recursion
                }
            }

            // Console output removed - logs available via getLogs()
        }

        func getLogs() -> [String] {
            logs
        }

        func clear() {
            logs.removeAll()
            // Clear log file too
            if let logFileURL = logFileURL {
                try? FileManager.default.removeItem(at: logFileURL)
            }
        }

        func toggleLogging() {
            isEnabled.toggle()
        }

        func isLoggingEnabled() -> Bool {
            isEnabled
        }
    }
}