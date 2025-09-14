@preconcurrency import Testing
@testable import BonjourScanner
import Foundation

struct LoggingLevelFilteringTests {
    @Test @MainActor func testThresholdFiltersLowerLevels() async throws {
        let logger = LoggingService.Logger(maxSize: 50, threshold: .warn)
        let coordinator = LoggingCoordinator(logger: logger) { _ in }

        coordinator.log("This is info and should be filtered", level: .info)
        coordinator.log("This is debug and should be filtered", level: .debug)
        coordinator.log("Warn should appear", level: .warn)
        coordinator.log("Error should appear", level: .error)

        // Poll for required logs instead of fixed sleep
        let appeared = await waitFor(timeout: 1.0, pollInterval: 0.04) {
            let logs = await logger.getLogs()
            return logs.contains { $0.contains("Warn should appear") } && logs.contains { $0.contains("Error should appear") }
        }
        #expect(appeared)
        let logs = await logger.getLogs()
        #expect(!logs.contains { $0.contains("info and should be filtered") })
        #expect(!logs.contains { $0.contains("debug and should be filtered") })
    }

    @Test @MainActor func testDynamicThresholdLowersVerbosity() async throws {
        let logger = LoggingService.Logger(maxSize: 50, threshold: .info)
        let coordinator = LoggingCoordinator(logger: logger) { _ in }

        coordinator.log("Initial debug suppressed", level: .debug)
        // Poll to ensure the debug log has NOT appeared yet
        let suppressed = await waitFor(timeout: 0.2, pollInterval: 0.02) {
            !(await logger.getLogs()).contains { $0.contains("Initial debug suppressed") }
        }
        #expect(suppressed)

        coordinator.setThreshold(.debug)
        // Immediately emit a debug message now allowed and poll for it
        coordinator.log("Later debug visible", level: .debug)
        let appeared = await waitFor(timeout: 1.0, pollInterval: 0.04) {
            let logs = await logger.getLogs()
            return logs.contains { $0.contains("Later debug visible") }
        }
        #expect(appeared)
    }

    @Test @MainActor func testPersistenceRoundTrip() async throws {
        UserDefaults.standard.removeObject(forKey: "logLevelThreshold")
        let model1 = AppModel(loadFromICloud: false)
        #expect(model1.logLevel == .info)
        model1.setLogLevel(.debug)
        // Poll until the persisted value is visible to a new model instance
        let persisted = await waitFor(timeout: 1.0, pollInterval: 0.05) {
            let probe = AppModel(loadFromICloud: false)
            let ok = probe.logLevel == .debug
            probe.__test_shutdown()
            return ok
        }
        #expect(persisted)
        let model2 = AppModel(loadFromICloud: false)
        #expect(model2.logLevel == .debug)
        model2.loggingCoordinator.log("Debug should appear", level: .debug)
        model2.loggingCoordinator.log("Trace should be filtered", level: .trace)
        let appeared = await waitFor(timeout: 1.0, pollInterval: 0.04) {
            let logs = await model2.logger.getLogs()
            return logs.contains { $0.contains("Debug should appear") }
        }
        #expect(appeared)
        let logs = await model2.logger.getLogs()
        #expect(!logs.contains { $0.contains("Trace should be filtered") })
        model1.__test_shutdown()
        model2.__test_shutdown()
    }
}
