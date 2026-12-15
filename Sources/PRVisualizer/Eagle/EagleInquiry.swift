import PRCore
import SwiftUI

struct EagleInquiry: EnvironmentKey {
    static let defaultValue: EagleInquiry? = nil
    let picking: Bool
    let selected: EagleTarget?
    let ask: @MainActor (EagleTarget) -> Void
    let highlight: @MainActor (String, String, EagleTarget?) -> DiagramSelection
}

extension EnvironmentValues {
    var eagleInquiry: EagleInquiry? {
        get { self[EagleInquiry.self] }
        set { self[EagleInquiry.self] = newValue }
    }
}

struct EagleText: View {
    let text: String
    let size: CGFloat
    var weight = "Medium"
    var color = SketchInk.pencil
    var tracking: CGFloat = 0
    var target: EagleTarget?
    @Environment(\.eagleInquiry) private var inquiry

    var body: some View {
        let face = "Figtree-\(weight)"
        Group {
            if let inquiry {
                DiagramText(text, font: NSFont(name: face, size: size) ?? .systemFont(ofSize: size),
                            color: NSColor(color), spacing: 0, tracking: tracking) { phrase in
                    inquiry.highlight(phrase, text, target)
                }
            } else {
                Text(verbatim: text).font(.custom(face, size: size)).tracking(tracking).foregroundStyle(color)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Keep navigation as the default. A single pick opens a thread without moving playback.
struct EagleButton<Label: View>: View {
    let target: EagleTarget
    let name: String
    let hint: String
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @Environment(\.eagleInquiry) private var inquiry
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var hovering = false

    var body: some View {
        let picking = inquiry?.picking == true
        let selected = inquiry?.selected == target
        let highlight = selected || (picking && hovering)
        let ask = "Ask about \(name)"
        Button {
            if let inquiry, picking { inquiry.ask(target) }
            else { action() }
        } label: {
            label()
                .overlay {
                    if highlight || picking {
                        RoundedRectangle(cornerRadius: 9)
                            .fill(SketchInk.start.wash.opacity(highlight ? 0.18 : 0.09))
                            .strokeBorder(SketchInk.start.accent.opacity(highlight ? 1 : 0), lineWidth: 2.5)
                            .allowsHitTesting(false)
                    }
                }
                .animation(reduced ? nil : .easeOut(duration: 0.14), value: highlight)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(picking ? ask : hint)
        .accessibilityLabel(picking ? ask : hint)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityActions {
            if let inquiry { Button(ask) { inquiry.ask(target) } }
        }
        .contextMenu {
            if let inquiry {
                Button(ask, systemImage: "bubble.left") { inquiry.ask(target) }
            }
        }
        .id(target)
    }
}
