@testable import BonjourScanner
import SwiftUI
import Testing

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

@Suite("AppTheme background-thread color resolution")
struct AppThemeTests {
    @Test func dynamicColorsResolveSafelyOffMainActor() async {
        let distinct = await Task.detached {
            let accent = AppTheme.accent
            let onAccent = AppTheme.onAccent
            #if os(macOS)
                guard
                    let lightApp = NSAppearance(named: .aqua),
                    let darkApp = NSAppearance(named: .darkAqua)
                else {
                    return false
                }
                let lightAccent = NSColor(accent)
                let darkAccent = NSColor(accent)
                let lightOnAccent = NSColor(onAccent)
                let darkOnAccent = NSColor(onAccent)

                var lightAccentRGB: (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
                var darkAccentRGB: (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
                var lightOnRGB: CGFloat = 0
                var darkOnRGB: CGFloat = 0

                lightApp.performAsCurrentDrawingAppearance {
                    let c = lightAccent.usingColorSpace(.sRGB) ?? lightAccent
                    lightAccentRGB = (c.redComponent, c.greenComponent, c.blueComponent)
                    let o = lightOnAccent.usingColorSpace(.sRGB) ?? lightOnAccent
                    lightOnRGB = o.redComponent
                }
                darkApp.performAsCurrentDrawingAppearance {
                    let c = darkAccent.usingColorSpace(.sRGB) ?? darkAccent
                    darkAccentRGB = (c.redComponent, c.greenComponent, c.blueComponent)
                    let o = darkOnAccent.usingColorSpace(.sRGB) ?? darkOnAccent
                    darkOnRGB = o.redComponent
                }
                return lightAccentRGB != darkAccentRGB && lightOnRGB != darkOnRGB
            #else
                let lightTraits = UITraitCollection(userInterfaceStyle: .light)
                let darkTraits = UITraitCollection(userInterfaceStyle: .dark)
                let lightAccent = UIColor(accent).resolvedColor(with: lightTraits)
                let darkAccent = UIColor(accent).resolvedColor(with: darkTraits)
                let lightOnAccent = UIColor(onAccent).resolvedColor(with: lightTraits)
                let darkOnAccent = UIColor(onAccent).resolvedColor(with: darkTraits)
                return lightAccent != darkAccent && lightOnAccent != darkOnAccent
            #endif
        }.value
        #expect(distinct)
    }
}
