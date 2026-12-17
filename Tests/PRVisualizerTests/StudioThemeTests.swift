import SwiftUI
import Testing
@testable import PRVisualizer

struct StudioThemeTests {
    @Test func appearanceFollowsSystemUnlessExplicitlyOverridden() {
        #expect(StudioScheme.automatic.preferred == nil)
        #expect(StudioScheme.dark.preferred == .dark)
        #expect(StudioScheme.light.preferred == .light)
    }

    @Test func accessibilitySettingsKeepTheChosenHueAndDensity() {
        let theme = StudioTheme(hue: .blue, material: .glass, dark: true, compact: true)
        for pair in [(true, false), (false, true), (true, true)] {
            let resolved = theme.resolved(reduceTransparency: pair.0, increasedContrast: pair.1)
            #expect(resolved.material == .solid)
            #expect(resolved.hue == .blue && resolved.dark && resolved.compact)
            #expect(resolved.highContrast == pair.1)
        }
        #expect(theme.resolved(reduceTransparency: false, increasedContrast: false) == theme)
        #expect(theme.rowInset < StudioTheme().rowInset)
    }

    @Test func filledControlsHaveLegibleLabelsForEveryPalette() {
        func luminance(_ color: Color) -> Double {
            let rgb = color.resolve(in: EnvironmentValues())
            return 0.2126 * Double(rgb.linearRed) + 0.7152 * Double(rgb.linearGreen) + 0.0722 * Double(rgb.linearBlue)
        }
        for dark in [true, false] {
            for highContrast in [true, false] {
                let theme = StudioTheme(dark: dark, highContrast: highContrast)
                #expect(1.05 / (luminance(theme.messageBlue) + 0.05) >= 4.5)
            }
            for hue in StudioAccent.allCases {
                let theme = StudioTheme(hue: hue, dark: dark)
                let a = luminance(theme.accent), b = luminance(theme.onAccent)
                #expect((max(a, b) + 0.05) / (min(a, b) + 0.05) >= 4.5)
            }
        }
    }
}
