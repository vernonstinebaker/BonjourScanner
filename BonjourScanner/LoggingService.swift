import Foundation

struct LoggingService {
    actor Logger {
        private var logs: [String] = []
        private let maxSize: Int

        init(maxSize: Int = 1000) {
            self.maxSize = maxSize
        }

        func log(_ message: String) {
            logs.append(message)
            if logs.count > maxSize {
                logs.removeFirst(logs.count - maxSize)
            }
        }

        func getLogs() -> [String] {
            logs
        }

        func clear() {
            logs.removeAll()
        }
    }
}