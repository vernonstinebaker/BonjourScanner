import XCTest
import SwiftUI
@testable import BonjourScanner

final class ServiceChipColorTests: XCTestCase {
    // Helper to attempt approximate color equality by rendering into RGBA via UIColor / NSColor
    private func components(_ color: Color) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        #if os(macOS)
        let ns = NSColor(color)
        return (ns.redComponent, ns.greenComponent, ns.blueComponent, ns.alphaComponent)
        #else
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r,g,b,a)
        #endif
    }
    private func colorsEqual(_ lhs: Color, _ rhs: Color, tol: CGFloat = 0.0001) -> Bool {
        let lc = components(lhs); let rc = components(rhs)
        return abs(lc.r-rc.r) < tol && abs(lc.g-rc.g) < tol && abs(lc.b-rc.b) < tol && abs(lc.a-rc.a) < tol
    }
    func testColorMappingsKnownPrefixes() {
        let labels = [
            "ssh", "https", "http", "dns", "dhcp", "smb",
            "airplay audio", "airplay", "homekit", "printer", "ipp",
            "mi io cloud", "chromecast", "spotify", ":weird"
        ]
        // Collect colors
        let colors = labels.map { serviceChipColor(for: $0) }
        XCTAssertEqual(colors.count, labels.count)
        // Basic sanity: no color is fully transparent
        for c in colors { XCTAssertNotEqual(c.opacity, 0.0) }
        // Group pairs that intentionally should share identical base hues
        let httpColor = serviceChipColor(for: "http")
        let httpsColor = serviceChipColor(for: "https")
        // Opacity distinction: https fully opaque, http slightly translucent
        XCTAssertNotEqual(httpColor.opacity, httpsColor.opacity, "HTTP variant should differ by opacity")
        let printerColor = serviceChipColor(for: "printer")
        let ippColor = serviceChipColor(for: "ipp")
        // Expect identical color reference for printer vs ipp
        XCTAssertTrue(colorsEqual(printerColor, ippColor), "Printer and IPP should map to same color")
        // AirPlay variants differ by opacity
        let airplay = serviceChipColor(for: "airplay")
        let airplayAudio = serviceChipColor(for: "airplay audio")
        XCTAssertNotEqual(airplay.opacity, airplayAudio.opacity)
    }

    func testFallbackColor() {
        let fallback = serviceChipColor(for: "unknown-service")
        // Unknown should not collide with a known strong color like SSH
        let ssh = serviceChipColor(for: "ssh")
        XCTAssertFalse(colorsEqual(fallback, ssh))
    }
}
