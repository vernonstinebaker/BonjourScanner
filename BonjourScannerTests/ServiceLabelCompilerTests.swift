import XCTest
@testable import BonjourScanner

@MainActor
final class ServiceLabelCompilerTests: XCTestCase {
    override func setUp() { ServiceLabelCompiler.resetStats() }

    func testEmptyServices() {
        let result = ServiceLabelCompiler.shared.compile(for: [])
        XCTAssertTrue(result.pillLabels.isEmpty)
        XCTAssertEqual(result.overflow, 0)
    }

    func testSingleService() {
        let s = ServiceInfo(name: "A", port: 80, type: "_http._tcp.")
        let result = ServiceLabelCompiler.shared.compile(for: [s])
        XCTAssertEqual(result.pillLabels, [s.displayName])
    }

    func testDuplicateServicesShowsMultiplicity() {
        let s1 = ServiceInfo(name: "A1", port: 80, type: "_http._tcp.")
        let s2 = ServiceInfo(name: "A2", port: 80, type: "_http._tcp.")
        let result = ServiceLabelCompiler.shared.compile(for: [s1, s2])
        XCTAssertEqual(result.pillLabels.first?.contains("×2"), true)
    }

    func testOverflowAddsPlusPill() {
        var services: Set<ServiceInfo> = []
        for i in 0..<12 { services.insert(ServiceInfo(name: "S\(i)", port: 1000 + i, type: "_custom._tcp.")) }
        let result = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 8)
        XCTAssertEqual(result.pillLabels.count, 9) // 8 + overflow pill
        XCTAssertTrue(result.pillLabels.last?.hasPrefix("+") == true)
        XCTAssertEqual(result.overflow, services.count - 8)
    }

    func testStableAlphabeticalGrouping() {
        let names = ["Zeta", "Alpha", "Mike"]
        let services = Set(names.enumerated().map { ServiceInfo(name: "\($0.element)\($0.offset)", port: 8000 + $0.offset, type: "_x._tcp.") })
        let result = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 10)
        let sorted = result.pillLabels.sorted()
        XCTAssertEqual(result.pillLabels, sorted)
    }

    func testCustomMaxVisibleFive() {
        var services: Set<ServiceInfo> = []
        for i in 0..<11 { services.insert(ServiceInfo(name: "S\(i)", port: 9000 + i, type: "_y._tcp.")) }
        let result = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 5)
        XCTAssertEqual(result.pillLabels.count, 6) // 5 + overflow
        XCTAssertTrue(result.pillLabels.last?.hasPrefix("+") == true)
        XCTAssertEqual(result.overflow, services.count - 5)
    }

    func testCacheHitAndMissCounts() {
        var services: Set<ServiceInfo> = []
        for i in 0..<5 { services.insert(ServiceInfo(name: "S\(i)", port: 7000 + i, type: "_c._tcp.")) }
        _ = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 4) // miss
        _ = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 4) // hit
        var stats = ServiceLabelCompiler.stats()
        XCTAssertEqual(stats.misses, 1)
        XCTAssertEqual(stats.hits, 1)
        _ = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 5) // different key -> miss
        stats = ServiceLabelCompiler.stats()
        XCTAssertEqual(stats.misses, 2)
        XCTAssertEqual(stats.hits, 1)
    }
}
