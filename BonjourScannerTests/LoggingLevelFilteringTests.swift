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

        try await Task.sleep(nanoseconds: 150_000_000) // allow async tasks to flush
        let logs = await logger.getLogs()
        #expect(logs.contains { $0.contains("Warn should appear") })
        #expect(logs.contains { $0.contains("Error should appear") })
        #expect(!logs.contains { $0.contains("info and should be filtered") })
        #expect(!logs.contains { $0.contains("debug and should be filtered") })
    }

    @Test @MainActor func testDynamicThresholdLowersVerbosity() async throws {
        let logger = LoggingService.Logger(maxSize: 50, threshold: .info)
        let coordinator = LoggingCoordinator(logger: logger) { _ in }

        coordinator.log("Initial debug suppressed", level: .debug)
        try await Task.sleep(nanoseconds: 80_000_000)
        #expect(!(await logger.getLogs()).contains { $0.contains("Initial debug suppressed") })

        coordinator.setThreshold(.debug)
        try await Task.sleep(nanoseconds: 30_000_000)

        coordinator.log("Later debug visible", level: .debug)
        try await Task.sleep(nanoseconds: 80_000_000)
        let logs = await logger.getLogs()
        #expect(logs.contains { $0.contains("Later debug visible") })
    }
}
