import XCTest
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif
@testable import BonjourScanner

final class ServiceChipColorTests: XCTestCase {
    // Helper to attempt approximate color equality by rendering into RGBA via UIColor / NSColor
    private func components(_ color: Color) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        #if os(macOS)
        let ns = NSColor(color)
        let converted = ns.usingColorSpace(.deviceRGB) ?? ns
        return (converted.redComponent, converted.greenComponent, converted.blueComponent, converted.alphaComponent)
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
        // Collect colors and ensure non-zero alpha
        for label in labels {
            let color = serviceChipColor(for: label)
            let comp = components(color)
            XCTAssertGreaterThan(comp.a, 0.0, "Color for \(label) unexpectedly fully transparent")
        }
        // HTTP vs HTTPS opacity distinction
        let httpA = components(serviceChipColor(for: "http")).a
        let httpsA = components(serviceChipColor(for: "https")).a
        XCTAssertNotEqual(httpA, httpsA, "HTTP variant should differ by opacity from HTTPS")
        // Printer vs IPP identical
        let printer = serviceChipColor(for: "printer")
        let ipp = serviceChipColor(for: "ipp")
        XCTAssertTrue(colorsEqual(printer, ipp), "Printer and IPP should map to same color")
        // AirPlay variants differ by opacity
        let airplay = components(serviceChipColor(for: "airplay")).a
        let airplayAudio = components(serviceChipColor(for: "airplay audio")).a
        XCTAssertNotEqual(airplay, airplayAudio, "AirPlay audio should have different opacity")
    }

    func testFallbackColor() {
        let fallback = serviceChipColor(for: "unknown-service")
        let ssh = serviceChipColor(for: "ssh")
        XCTAssertFalse(colorsEqual(fallback, ssh))
    }
}
