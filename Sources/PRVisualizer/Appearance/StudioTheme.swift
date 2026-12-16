import SwiftUI

enum StudioAccent: String, CaseIterable {
    case jade = "Jade", blue = "Lagoon", violet = "Iris", rose = "Rose", orange = "Amber", graphite = "Graphite"

    func color(dark: Bool, over base: Double = 0, strength: Double = 1) -> Color {
        let value = switch self {
        case .jade: dark ? 0x5CE2C0 : 0x006B55
        case .blue: dark ? 0x70C4FF : 0x005CA3
        case .violet: dark ? 0xBEA6FF : 0x6840BE
        case .rose: dark ? 0xFF9AAC : 0xB12351
        case .orange: dark ? 0xFFBD73 : 0x974300
        case .graphite: dark ? 0xD8DEE8 : 0x3E4A5C
        }
        func channel(_ shift: Int) -> Double {
            let component = Double((value >> shift) & 255) / 255
            return base + (component - base) * strength
        }
        return Color(red: channel(16), green: channel(8), blue: channel(0))
    }
}

enum StudioMaterial: String, CaseIterable {
    case glass = "Glass", frost = "Frost", solid = "Solid"
}

struct StudioTheme: Equatable {
    var hue: StudioAccent = .jade
    var material: StudioMaterial = .glass
    var dark = false
    var compact = false
    var highContrast = false

    var accent: Color { hue.color(dark: dark) }
    var onAccent: Color { dark ? Color(white: 0.075) : .white }
    var rowInset: CGFloat { compact ? 8 : 13 }
    var surface: Color { Color(white: dark ? 0.125 : 0.997) }
    var canvas: LinearGradient {
        let colors = [dark ? 0.10 : 0.12, 0.015, 0.05].map {
            hue.color(dark: dark, over: dark ? 0.085 : 0.963, strength: material == .solid ? 0 : $0)
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    func resolved(reduceTransparency: Bool, increasedContrast: Bool) -> Self {
        var theme = self
        if reduceTransparency || increasedContrast { theme.material = .solid }
        theme.highContrast = increasedContrast
        return theme
    }
}

struct StudioBackdrop: View {
    @Environment(\.studio) private var studio
    var body: some View { studio.canvas }
}

private struct StudioKey: EnvironmentKey {
    static let defaultValue = StudioTheme()
}

extension EnvironmentValues {
    var studio: StudioTheme {
        get { self[StudioKey.self] }
        set { self[StudioKey.self] = newValue }
    }
}

extension View {
    func studioGlass(cornerRadius: CGFloat, interactive: Bool = false) -> some View {
        modifier(StudioSurface(radius: cornerRadius, interactive: interactive, panel: false))
    }

    func studioPanel(cornerRadius: CGFloat) -> some View {
        modifier(StudioSurface(radius: cornerRadius, interactive: false, panel: true))
    }
}

private struct StudioSurface: ViewModifier {
    let radius: CGFloat
    let interactive: Bool
    let panel: Bool
    @Environment(\.studio) private var studio

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if panel || studio.material == .solid {
            content
                .background(studio.surface, in: shape)
                .overlay(shape.strokeBorder(.primary.opacity(studio.highContrast ? 0.45 : 0.075)).allowsHitTesting(false))
        } else {
            #if compiler(>=6.2)
            if #available(macOS 26, *), studio.material == .glass {
                content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
            } else {
                frosted(content, shape)
            }
            #else
            frosted(content, shape)
            #endif
        }
    }

    private func frosted(_ content: Content, _ shape: RoundedRectangle) -> some View {
        content
            .background(.regularMaterial, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(studio.dark ? 0.16 : 0.65)).allowsHitTesting(false))
            .shadow(color: .black.opacity(studio.dark ? 0.2 : 0.065), radius: 8, y: 3)
    }
}
