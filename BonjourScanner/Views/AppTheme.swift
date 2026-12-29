import SwiftUI

#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

/// Adaptive Light & Dark design tokens for BonjourScanner.
/// Marked `nonisolated` so SwiftUI's async display-link render thread can safely resolve dynamic color providers.
nonisolated enum AppTheme {
    /// Primary emerald/teal signal accent with strong AA contrast in both Light and Dark modes.
    static let accent: Color = {
        #if os(macOS)
            Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(red: 16 / 255, green: 217 / 255, blue: 149 / 255, alpha: 1)
                    : NSColor(red: 10 / 255, green: 127 / 255, blue: 90 / 255, alpha: 1)
            })
        #else
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 16 / 255, green: 217 / 255, blue: 149 / 255, alpha: 1)
                    : UIColor(red: 10 / 255, green: 127 / 255, blue: 90 / 255, alpha: 1)
            })
        #endif
    }()

    /// High-contrast foreground ink for text/icons rendered on top of `AppTheme.accent`.
    static let onAccent: Color = {
        #if os(macOS)
            Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(white: 0.05, alpha: 1)
                    : NSColor.white
            })
        #else
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(white: 0.05, alpha: 1)
                    : UIColor.white
            })
        #endif
    }()

    static var accentSoft: Color {
        accent.opacity(0.14)
    }

    static var windowBackground: Color {
        #if os(macOS)
            Color(nsColor: .windowBackgroundColor)
        #else
            Color(uiColor: .systemGroupedBackground)
        #endif
    }

    static var surfaceBackground: Color {
        #if os(macOS)
            Color(nsColor: .controlBackgroundColor)
        #else
            Color(uiColor: .secondarySystemGroupedBackground)
        #endif
    }

    static var elevatedBackground: Color {
        #if os(macOS)
            Color(nsColor: .underPageBackgroundColor)
        #else
            Color(uiColor: .tertiarySystemGroupedBackground)
        #endif
    }

    static var hairline: Color {
        Color.primary.opacity(0.09)
    }

    static var offlineDot: Color {
        Color.secondary.opacity(0.55)
    }
}

/// Shared card surface matching the subtle instrument aesthetic in both Light and Dark appearances.
struct InstrumentCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    var isSelected: Bool = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(isSelected ? AppTheme.accentSoft : AppTheme.surfaceBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        isSelected ? AppTheme.accent.opacity(0.45) : AppTheme.hairline,
                        lineWidth: isSelected ? 1.25 : 1
                    )
            )
    }
}

extension View {
    func instrumentCard(cornerRadius: CGFloat = 14, isSelected: Bool = false) -> some View {
        modifier(InstrumentCardModifier(cornerRadius: cornerRadius, isSelected: isSelected))
    }
}
