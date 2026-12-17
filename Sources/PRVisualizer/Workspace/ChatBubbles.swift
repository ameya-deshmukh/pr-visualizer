import SwiftUI

extension StudioTheme {
    func messageColors(outgoing: Bool) -> (fill: Color, text: Color) {
        if outgoing && material == .solid { return (accent, onAccent) }
        let fill = hue.color(dark: dark, over: dark ? 0.16 : 0.96, strength: outgoing ? 0.23 : 0.035)
        return (fill, .primary)
    }
}

struct ChatComposer: ViewModifier {
    let focused: Bool
    @Environment(\.studio) private var studio

    func body(content: Content) -> some View {
        let radius: CGFloat = studio.compact ? 14 : 17
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(.leading, 8).padding(studio.compact ? 4 : 5)
            .background(studio.accent.opacity(focused ? 0.055 : 0.025), in: shape)
            .studioGlass(cornerRadius: radius)
            .overlay {
                shape.strokeBorder(studio.accent.opacity(focused ? 0.85 : 0.10), lineWidth: focused ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
    }
}

struct ChatSendStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.studio) private var studio

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.callout.weight(.semibold))
            .padding(.horizontal, 12).frame(height: studio.compact ? 28 : 32)
            .foregroundStyle(enabled ? studio.onAccent : Color(white: studio.dark ? 0.72 : 0.36))
            .background(enabled ? studio.accent : Color.secondary.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed && !reduced ? 0.94 : 1)
            .animation(reduced ? nil : .snappy(duration: 0.18), value: configuration.isPressed)
    }
}

struct TypingDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.studio) private var studio

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduced)) { tick in
            HStack(spacing: 3) {
                ForEach(0..<3) { index in
                    let phase = tick.date.timeIntervalSinceReferenceDate * 6 - Double(index)
                    let lift = reduced ? 0 : max(0, sin(phase))
                    Circle().fill(studio.accent.opacity(0.65 + 0.35 * lift))
                        .frame(width: 5, height: 5).offset(y: -3 * lift)
                }
            }
        }
        .padding(.horizontal, 9).frame(height: 23)
        .background(studio.accent.opacity(0.1), in: Capsule())
        .accessibilityElement(children: .ignore)
    }
}

struct ChatBubble: ViewModifier {
    let outgoing: Bool
    @Environment(\.studio) private var studio

    func body(content: Content) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: outgoing ? 16 : 5,
                                           bottomTrailingRadius: outgoing ? 5 : 16, topTrailingRadius: 16)
        let colors = studio.messageColors(outgoing: outgoing)
        let edge = outgoing ? studio.accent : Color.primary
        content
            .foregroundStyle(colors.text)
            .padding(.horizontal, 13).padding(.vertical, studio.compact ? 6 : 8)
            .background {
                if studio.material == .solid {
                    shape.fill(colors.fill).strokeBorder(edge.opacity(studio.highContrast ? 0.55 : 0.08))
                } else {
                    let shine = studio.material == .glass
                    let rim = LinearGradient(colors: [edge.opacity(outgoing ? 0.36 : 0.12), edge.opacity(0.04),
                                                      edge.opacity(outgoing ? 0.18 : 0.07)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)
                    shape.fill(colors.fill.opacity(shine ? 0.86 : 0.96))
                        .fill(LinearGradient(colors: [.white.opacity(shine ? 0.08 : 0.035), .clear],
                                             startPoint: .top, endPoint: .center))
                        .strokeBorder(rim)
                }
            }
    }
}

struct SentMessage: View {
    let text: String
    var pending = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var arrived = false

    var body: some View {
        let sending = pending && !reduced && !arrived
        Text(verbatim: text)
            .font(.system(size: 14)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            .modifier(ChatBubble(outgoing: true))
            .frame(maxWidth: 560, alignment: .trailing)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .scaleEffect(sending ? 0.88 : 1, anchor: .bottomTrailing)
            .offset(y: sending ? 8 : 0)
            .onAppear {
                guard pending && !arrived else { return }
                withAnimation(reduced ? nil : .spring(duration: 0.32, bounce: 0.28)) { arrived = true }
            }
    }
}
