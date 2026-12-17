import SwiftUI

struct PanePreferences: DynamicProperty {
    @AppStorage("panes.pulls") var pulls = 0.0
    @AppStorage("panes.inbox") var inbox = 0.0
    @AppStorage("panes.chat") var chat = 0.0
    @AppStorage("panes.tutor") var tutor = 0.0
    @AppStorage("panes.diagramWidth") var diagramWidth = 0.0
    @AppStorage("panes.diagramHeight") var diagramHeight = 0.0

    func reset() {
        pulls = 0
        inbox = 0
        chat = 0
        tutor = 0
        diagramWidth = 0
        diagramHeight = 0
    }
}

struct PaneSize {
    let value: CGFloat
    let bounds: ClosedRange<CGFloat>

    init(_ preferred: Double, automatic: CGFloat, minimum: CGFloat, maximum: CGFloat) {
        let upper = max(0, maximum)
        bounds = min(minimum, upper)...upper
        let requested = preferred.isFinite && preferred > 0 ? preferred : automatic
        value = min(upper, max(bounds.lowerBound, requested))
    }

    func adjusted(from start: CGFloat, by delta: CGFloat) -> CGFloat {
        min(bounds.upperBound, max(bounds.lowerBound, start + delta))
    }

    static func tutor(_ preference: Double, width: CGFloat, gap: CGFloat) -> Self {
        PaneSize(preference, automatic: min(410, width * 0.33), minimum: 296,
                 maximum: width - gap - 556)
    }

    static let diagramMinimum = CGSize(width: 550, height: 360)

    static func diagram(width: Double, height: Double, available: CGSize) -> CGSize {
        CGSize(width: PaneSize(width, automatic: 960, minimum: diagramMinimum.width, maximum: available.width).value,
               height: PaneSize(height, automatic: 710, minimum: diagramMinimum.height, maximum: available.height).value)
    }

    static func chat(_ preference: Double, height: CGFloat, controls: CGFloat,
                     transcript: CGFloat) -> Self {
        let minimum = controls + (transcript > 0 ? 56 : 0)
        return PaneSize(preference, automatic: max(controls, transcript), minimum: minimum,
                        maximum: min(height, max(minimum, height - 120)))
    }
}

struct PaneDivider: View {
    let name: String
    let edge: Edge
    let size: PaneSize
    @Binding var preferred: Double
    @Environment(\.studio) private var studio
    @State private var hovering = false
    @State private var origin: CGFloat?
    @FocusState private var focused: Bool

    private var vertical: Bool { edge == .leading || edge == .trailing }
    private var sign: CGFloat { edge == .leading || edge == .top ? 1 : -1 }

    var body: some View {
        let active = hovering || focused || origin != nil
        Capsule()
            .fill(active ? studio.accent : Color.primary.opacity(0.26))
            .frame(width: vertical ? 3 : 38, height: vertical ? 38 : 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .background(DividerCursor(vertical: vertical))
            .onHover { hovering = $0 }
            .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { drag in
                    let start = origin ?? size.value
                    origin = start
                    let movement = vertical ? drag.translation.width : drag.translation.height
                    preferred = size.adjusted(from: start, by: sign * movement)
                }
                .onEnded { _ in origin = nil })
            .onTapGesture(count: 2) { preferred = 0 }
            .contextMenu {
                Button("Make \(name) larger") { step(1) }
                Button("Make \(name) smaller") { step(-1) }
                Divider()
                Button("Reset size") { preferred = 0 }
            }
            .focusable().focusEffectDisabled().focused($focused)
            .onKeyPress(vertical ? .leftArrow : .upArrow) { step(-sign); return .handled }
            .onKeyPress(vertical ? .rightArrow : .downArrow) { step(sign); return .handled }
            .accessibilityElement()
            .accessibilityLabel("Resize \(name)")
            .accessibilityValue("\(Int(size.value)) points")
            .accessibilityAdjustableAction { step($0 == .increment ? 1 : -1) }
            .help("Drag to resize \(name). Double-click to reset.")
    }

    private func step(_ direction: CGFloat) {
        preferred = size.adjusted(from: size.value, by: direction * 24)
    }
}

extension View {
    func sidebarSize(_ size: PaneSize, preferred: Binding<Double>, onRight: Bool) -> some View {
        frame(width: size.value)
            .overlay(alignment: onRight ? .leading : .trailing) {
                PaneDivider(name: "sidebar", edge: onRight ? .trailing : .leading,
                            size: size, preferred: preferred)
                    .frame(width: 12).offset(x: onRight ? -6 : 6)
            }
            .zIndex(1)
    }
}

private struct DividerCursor: NSViewRepresentable {
    let vertical: Bool

    func makeNSView(context: Context) -> CursorView {
        let view = CursorView()
        view.cursor = vertical ? .resizeLeftRight : .resizeUpDown
        return view
    }

    func updateNSView(_ view: CursorView, context: Context) {}

    final class CursorView: NSView {
        var cursor = NSCursor.arrow
        override func resetCursorRects() { addCursorRect(visibleRect, cursor: cursor) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
