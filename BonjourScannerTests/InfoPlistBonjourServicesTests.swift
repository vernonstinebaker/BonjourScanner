import BonjourCore
import Foundation
import Testing

@Suite("Info.plist NSBonjourServices coverage")
struct InfoPlistBonjourServicesTests {
    @MainActor
    @Test func bundleDeclaresAllCommonBonjourServiceTypesWithoutTrailingDots() {
        let declared = Bundle.main.object(forInfoDictionaryKey: "NSBonjourServices") as? [String] ?? []
        #expect(!declared.isEmpty)
        #expect(declared.allSatisfy { !$0.hasSuffix(".") })

        let declaredSet = Set(declared)
        let expectedSet = Set(BonjourBrowser.commonServiceTypes.map {
            $0.hasSuffix(".") ? String($0.dropLast()) : $0
        })
        let missing = expectedSet.subtracting(declaredSet)
        #expect(missing.isEmpty, "Missing NSBonjourServices entries: \(missing.sorted())")
    }
}
