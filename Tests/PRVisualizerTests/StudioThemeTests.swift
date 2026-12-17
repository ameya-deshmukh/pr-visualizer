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

    @Test(arguments: [true, false])
    func filledControlsAndMessagesHaveLegibleLabelsForEveryPalette(dark: Bool) {
        var environment = EnvironmentValues()
        environment.colorScheme = dark ? .dark : .light
        func luminance(_ color: Color) -> Double {
            let rgb = color.resolve(in: environment)
            return 0.2126 * Double(rgb.linearRed) + 0.7152 * Double(rgb.linearGreen) + 0.0722 * Double(rgb.linearBlue)
        }
        func contrast(_ fill: Color, _ label: Color) -> Double {
            let a = luminance(fill), b = luminance(label)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
        for material in StudioMaterial.allCases {
            var sentFills = Set<Color>()
            for hue in StudioAccent.allCases {
                let theme = StudioTheme(hue: hue, material: material, dark: dark)
                let sent = theme.messageColors(outgoing: true)
                let reply = theme.messageColors(outgoing: false)
                #expect(contrast(theme.accent, theme.onAccent) >= 4.5)
                #expect(contrast(sent.fill, sent.text) >= 4.5)
                #expect(contrast(reply.fill, reply.text) >= 4.5)
                #expect(sent.fill != reply.fill)
                sentFills.insert(sent.fill)
            }
            #expect(sentFills.count == StudioAccent.allCases.count)
        }
    }
}
