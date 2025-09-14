#if SINGLE_TEST_WRAPPERS
import XCTest
@testable import BonjourScanner

final class ClassificationDedupeTests_XCTest: XCTestCase {
    @MainActor
    func testBurstUpdatesCollapseToSingleClassification_wrapper() async throws {
        try await ClassificationDedupeTests().testBurstUpdatesCollapseToSingleClassification()
    }
}
#endif
