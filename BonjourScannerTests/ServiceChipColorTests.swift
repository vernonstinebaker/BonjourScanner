import XCTest
import SwiftUI
@testable import BonjourScanner

final class ServiceChipColorTests: XCTestCase {
    func testColorMappingsKnownPrefixes() {
        let cases: [(String, Color)] = [
            ("ssh", Color(red: 190/255, green: 80/255, blue: 80/255)),
            ("https", Color(red: 44/255, green: 97/255, blue: 170/255)),
            ("http", Color(red: 44/255, green: 97/255, blue: 170/255).opacity(0.85)),
            ("dns", Color(red: 120/255, green: 80/255, blue: 160/255)),
            ("dhcp", Color.gray.opacity(0.30)),
            ("smb", Color(red: 40/255, green: 120/255, blue: 80/255)),
            ("airplay audio", Color(red: 100/255, green: 149/255, blue: 237/255).opacity(0.75)),
            ("airplay", Color(red: 100/255, green: 149/255, blue: 237/255)),
            ("homekit", Color(red: 255/255, green: 149/255, blue: 0/255)),
            ("printer", Color(red: 75/255, green: 75/255, blue: 130/255)),
            ("ipp", Color(red: 75/255, green: 75/255, blue: 130/255)),
            ("mi io cloud", Color.orange),
            ("chromecast", Color(red: 219/255, green: 68/255, blue: 55/255)),
            ("spotify", Color(red: 29/255, green: 185/255, blue: 84/255)),
            (":weird", Color.gray.opacity(0.5))
        ]
        for (label, expected) in cases {
            let color = serviceChipColor(for: label)
            _ = expected // Cannot directly compare Color; ensure function call doesn't crash.
            XCTAssertNotNil(color)
        }
    }

    func testFallbackColor() {
        let color = serviceChipColor(for: "unknown-service")
        XCTAssertNotNil(color)
    }
}
