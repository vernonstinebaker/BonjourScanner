@testable import BonjourCore
import Foundation
import Testing

@Suite(.serialized)
struct ServiceLabelCompilerTests {
    init() {
        ServiceLabelCompiler.resetStats()
    }

    @Test func `Empty services yields no labels or overflow`() {
        let result = ServiceLabelCompiler.shared.compile(for: [])
        #expect(result.pillLabels.isEmpty)
        #expect(result.overflow == 0)
    }

    @Test func `Single service uses display name`() {
        let service = ServiceInfo(name: "A", port: 80, type: "_http._tcp.")
        let result = ServiceLabelCompiler.shared.compile(for: [service])
        #expect(result.pillLabels == [service.displayName])
    }

    @Test func `Duplicate services show multiplicity`() {
        let s1 = ServiceInfo(name: "A1", port: 80, type: "_http._tcp.")
        let s2 = ServiceInfo(name: "A2", port: 80, type: "_http._tcp.")
        let result = ServiceLabelCompiler.shared.compile(for: [s1, s2])
        #expect(result.pillLabels.first?.contains("×2") == true)
    }

    @Test func `Overflow adds plus pill`() {
        let services = Set((0..<12).map { ServiceInfo(name: "S\($0)", port: 1000 + $0, type: "_custom._tcp.") })
        let result = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 8)
        #expect(result.pillLabels.count == 9)
        #expect(result.pillLabels.last == "+4")
        #expect(result.overflow == 4)
    }

    @Test func `Stable alphabetical grouping`() {
        let names = ["Zeta", "Alpha", "Mike"]
        let services = Set(names.enumerated().map { ServiceInfo(name: "\($0.element)\($0.offset)", port: 8000 + $0.offset, type: "_x._tcp.") })
        let result = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 10)
        #expect(result.pillLabels == result.pillLabels.sorted())
    }

    @Test func `Custom max visible five caps pills and counts overflow`() {
        let services = Set((0..<11).map { ServiceInfo(name: "S\($0)", port: 9000 + $0, type: "_y._tcp.") })
        let result = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 5)
        #expect(result.pillLabels.count == 6)
        #expect(result.pillLabels.last == "+6")
        #expect(result.overflow == 6)
    }

    @Test func `Cache tracks hits and misses across distinct keys`() {
        let services = Set((0..<5).map { ServiceInfo(name: "S\($0)", port: 7000 + $0, type: "_c._tcp.") })
        _ = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 4)
        _ = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 4)
        var stats = ServiceLabelCompiler.stats()
        #expect(stats.misses == 1)
        #expect(stats.hits == 1)
        _ = ServiceLabelCompiler.shared.compile(for: services, maxVisible: 5)
        stats = ServiceLabelCompiler.stats()
        #expect(stats.misses == 2)
        #expect(stats.hits == 1)
    }
}
