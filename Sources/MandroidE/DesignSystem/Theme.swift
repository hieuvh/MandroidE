import AppKit
import SwiftUI

/// Semantic surfaces follow macOS. Mint is reserved for branding and the primary action.
enum AppTheme {
    static let accent = Color(nsColor: NSColor(name: "MandroidE.Accent") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.45, green: 0.87, blue: 0.69, alpha: 1)
            : NSColor(srgbRed: 0.07, green: 0.40, blue: 0.29, alpha: 1)
    })
    static let onAccent = Color(nsColor: NSColor(name: "MandroidE.OnAccent") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.06, green: 0.15, blue: 0.11, alpha: 1) : .white
    })
    static let background = Color(nsColor: .windowBackgroundColor)
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let separator = Color(nsColor: .separatorColor)
    static let success = Color(nsColor: .systemGreen)
    static let warning = Color(nsColor: .systemOrange)
    static let error = Color(nsColor: .systemRed)
    enum Space {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
        static let page: CGFloat = 32
    }
    enum TypeStyle {
        static let title: Font = .largeTitle.weight(.semibold)
        static let section: Font = .headline
        static let mono: Font = .system(.caption, design: .monospaced)
    }
    static let radius: CGFloat = 10
}

struct PrimaryActionStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(isEnabled ? AppTheme.onAccent : Color.secondary)
            .background(isEnabled ? AppTheme.accent.opacity(configuration.isPressed ? 0.8 : 1) : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(RoundedRectangle(cornerRadius: 7))
    }
}

extension View {
    func sectionSurface() -> some View {
        padding(AppTheme.Space.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: AppTheme.radius))
            .overlay(RoundedRectangle(cornerRadius: AppTheme.radius).strokeBorder(AppTheme.separator, lineWidth: 0.5))
    }
}
