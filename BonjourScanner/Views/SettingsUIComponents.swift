import SwiftUI

/// Settings UI components aligned with the fleet `llmchat-mac-settings-ui` design system.
struct SettingsGlassSurface<Content: View>: View {
    var cornerRadius: CGFloat = 14
    var emphasis: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(emphasis ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.thinMaterial))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
            )
    }
}

struct SettingsSectionCard<Content: View>: View {
    let icon: String
    let title: String
    var subtitle: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        SettingsGlassSurface {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 7) {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppTheme.accent)
                        Text(title.uppercased())
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.6)
                            .foregroundStyle(.secondary)
                    }
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                content()
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct SettingsTagBadge: View {
    let text: String
    var tint: Color?

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(0.5)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(tint ?? .secondary)
            .background((tint ?? .primary).opacity(tint == nil ? 0.06 : 0.12))
            .clipShape(Capsule())
    }
}

struct SettingsHeader: View {
    let title: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 21, weight: .semibold, design: .rounded))
            Text(description)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(height: 1)
        }
    }
}

struct SettingsActionButtonStyle: ButtonStyle {
    var isPrimary: Bool = false
    var isDestructive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(foregroundColor)
            .background(backgroundShape)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isPrimary ? 0 : 1)
            )
            .opacity(configuration.isPressed ? 0.82 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        if isPrimary { return AppTheme.onAccent }
        if isDestructive { return .red }
        return .primary
    }

    private var backgroundShape: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(
                isPrimary
                    ? AnyShapeStyle(AppTheme.accent)
                    : (isDestructive ? AnyShapeStyle(Color.red.opacity(0.10)) : AnyShapeStyle(.thinMaterial))
            )
    }

    private var borderColor: Color {
        isDestructive ? Color.red.opacity(0.25) : Color.primary.opacity(0.10)
    }
}
