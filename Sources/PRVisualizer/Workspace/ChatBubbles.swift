import SwiftUI

extension StudioTheme {
    var messageBlue: Color {
        highContrast ? StudioAccent.blue.color(dark: false) : Color(red: 0.025, green: 0.4, blue: 0.86)
    }
}

struct ChatSendStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.studio) private var studio

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.callout.weight(.semibold))
            .padding(.horizontal, 12).frame(height: studio.compact ? 28 : 32)
            .foregroundStyle(enabled ? .white : Color.secondary)
            .background(enabled ? studio.messageBlue : Color.secondary.opacity(0.12), in: Capsule())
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
        let neutral = studio.hue.color(dark: studio.dark, over: studio.dark ? 0.165 : 0.96, strength: 0.04)
        content
            .foregroundStyle(outgoing ? .white : Color.primary)
            .padding(.horizontal, 13).padding(.vertical, studio.compact ? 6 : 8)
            .background(outgoing ? studio.messageBlue : neutral, in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(studio.highContrast ? 0.48 : 0.055)).allowsHitTesting(false))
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
