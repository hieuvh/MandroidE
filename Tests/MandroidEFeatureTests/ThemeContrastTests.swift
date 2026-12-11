import AppKit
import SwiftUI
import Testing
@testable import MandroidE

@Suite("Design system contrast") @MainActor
struct ThemeContrastTests {
    @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
    func primaryActionTextMeetsNormalTextContrast(appearanceName: NSAppearance.Name) throws {
        let appearance = try #require(NSAppearance(named: appearanceName))
        var foreground: NSColor?
        var background: NSColor?
        appearance.performAsCurrentDrawingAppearance {
            foreground = NSColor(AppTheme.onAccent).usingColorSpace(.sRGB)
            background = NSColor(AppTheme.accent).usingColorSpace(.sRGB)
        }
        let foregroundLuminance = luminance(try #require(foreground))
        let backgroundLuminance = luminance(try #require(background))
        let ratio = (max(foregroundLuminance, backgroundLuminance) + 0.05) / (min(foregroundLuminance, backgroundLuminance) + 0.05)
        print("PRIMARY_ACTION_CONTRAST", appearanceName.rawValue, ratio)
        #expect(ratio >= 4.5)
    }
    private func luminance(_ color: NSColor) -> Double {
        func linear(_ component: Double) -> Double {
            component <= 0.04045 ? component / 12.92 : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
    }
}
