@testable import BonjourScanner
import Foundation
import SwiftUI
import Testing

#if os(macOS)
import AppKit
#else
import UIKit
#endif

struct ServiceChipColorTests {
    private func components(_ color: Color) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        #if os(macOS)
        let ns = NSColor(color)
        let converted = ns.usingColorSpace(.deviceRGB) ?? ns
        return (converted.redComponent, converted.greenComponent, converted.blueComponent, converted.alphaComponent)
        #else
        let ui = UIColor(color)
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b, a)
        #endif
    }

    private func colorsEqual(_ lhs: Color, _ rhs: Color, tol: CGFloat = 0.0001) -> Bool {
        let lc = components(lhs)
        let rc = components(rhs)
        return abs(lc.r - rc.r) < tol && abs(lc.g - rc.g) < tol && abs(lc.b - rc.b) < tol && abs(lc.a - rc.a) < tol
    }

    @Test(arguments: [
        "ssh", "https", "http", "dns", "dhcp", "smb",
        "airplay audio", "airplay", "homekit", "printer", "ipp",
        "mi io cloud", "chromecast", "spotify", ":weird"
    ])
    func `Known prefixes produce visible non-transparent colors`(label: String) {
        let comp = components(serviceChipColor(for: label))
        #expect(comp.a > 0.0, "Color for \(label) unexpectedly transparent")
    }

    @Test func `Semantic color relationships match protocol groups`() {
        let httpA = components(serviceChipColor(for: "http")).a
        let httpsA = components(serviceChipColor(for: "https")).a
        #expect(httpA != httpsA)

        #expect(colorsEqual(serviceChipColor(for: "printer"), serviceChipColor(for: "ipp")))

        let airplay = components(serviceChipColor(for: "airplay")).a
        let airplayAudio = components(serviceChipColor(for: "airplay audio")).a
        #expect(airplay != airplayAudio)
    }

    @Test func `Fallback color differs from SSH color`() {
        #expect(!colorsEqual(serviceChipColor(for: "unknown-service"), serviceChipColor(for: "ssh")))
    }
}
