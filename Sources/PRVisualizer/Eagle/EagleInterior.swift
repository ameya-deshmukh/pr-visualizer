import PRCore
import SwiftUI

extension EagleScenario.Hop.Kind {
    var glyph: String {
        switch self {
        case .call: "arrow.down.left"
        case .check: "diamond"
        case .write: "square.and.pencil"
        case .send: "paperplane.fill"
        case .reply: "arrow.uturn.left"
        case .stop: "xmark.octagon.fill"
        }
    }
}

/// Each column represents a part. Rows are real operations in the supplied simulation.
struct EagleInterior: View {
    let trace: EagleTrace
    let point: EagleTrace.Point
    let progress: Double
    let compact: Bool
    let inspect: (Int) -> Void
    let seek: (EagleTrace.Point) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced

    private var ink: SketchInk { point.after ? .after : .before }
    private var history: [EagleTrace.Point] {
        trace.points.filter {
            $0.after == point.after && ($0.step < point.step || ($0.step == point.step && $0.offset <= point.offset))
        }
    }

    var body: some View {
        GeometryReader { area in
            let layout = EagleWiring(trace: trace, point: point, size: area.size)
            let visited = history
            ZStack(alignment: .topLeading) {
                ForEach(layout.columns) { column in
                    let items = visited.filter { $0.hop.part == column.id }
                    let active = column.id == point.hop.part
                    let tone = active ? ink : SketchInk.start
                    let rect = column.rect
                    RoundedRectangle(cornerRadius: 15)
                        .fill(tone.wash.opacity(active ? 0.32 : 0.2))
                        .stroke(tone.accent.opacity(active ? 0.82 : 0.37), lineWidth: active ? 1.9 : 1.25)
                        .frame(width: rect.width, height: rect.height)
                        .overlay(alignment: .top) { heading(column, tone: tone) }
                        .overlay(alignment: .bottom) { state(items.last?.hop, active: active) }
                        .position(x: rect.midX, y: rect.midY)
                    ForEach(column.operations.indices, id: \.self) { i in
                        let box = column.ports[i]
                        let name = column.operations[i]
                        if let target = trace.occurrence(part: column.id, operation: name, near: point) {
                            operation(target, seen: items.contains { $0.hop.operation == name }, box: box)
                                .position(x: box.midX, y: box.midY)
                        }
                    }
                }
                EagleConnections(layout: layout, visited: visited, progress: progress, ink: ink)
            }
        }
        .frame(height: compact ? 218 : 254)
    }

    private func heading(_ column: EagleWiring.Column, tone: SketchInk) -> some View {
        let part = trace.parts[column.id]
        let icon = illustration(column.id)
        return Button { inspect(column.id) } label: {
            HStack(spacing: 6) {
                SketchPlate(scene: icon, ink: tone).equatable()
                    .frame(width: column.rect.width < 200 ? 32 : 45, height: 32)
                Text(verbatim: part.name).font(.custom("Figtree-Bold", size: 15))
                    .lineLimit(2).minimumScaleFactor(0.76).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(tone.accent)
            }
            .frame(height: 47).padding(.horizontal, 10).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help("Explore \(part.name) · \(part.role)")
        .accessibilityLabel("Explore \(part.name)")
    }

    private func state(_ hop: EagleScenario.Hop?, active: Bool) -> some View {
        HStack(spacing: 5) {
            if let hop {
                Image(systemName: hop.kind == .stop ? hop.kind.glyph : "circle.fill")
                    .font(.system(size: hop.kind == .stop ? 11 : 6))
                Text(verbatim: hop.value).font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .lineLimit(2).minimumScaleFactor(0.81).contentTransition(.numericText())
            } else {
                Text("Idle").font(.custom("Figtree-Medium", size: 13))
            }
        }
        .padding(.horizontal, 9).frame(height: 34)
        .foregroundStyle(active ? ink.accent : SketchInk.pencil.opacity(0.72))
        .animation(reduced ? nil : .easeOut(duration: 0.23), value: hop)
    }

    private func operation(_ target: EagleTrace.Point, seen: Bool, box: CGRect) -> some View {
        let active = target == point
        let otherRun = target.after != point.after
        let color = target.hop.kind == .stop ? Color(red: 0.76, green: 0.20, blue: 0.12) : ink.accent
        let card = RoundedRectangle(cornerRadius: 7)
        return Button { seek(target) } label: {
            HStack(spacing: 5) {
                Image(systemName: target.hop.kind.glyph).font(.system(size: 11, weight: .bold))
                    .scaleEffect(active && !reduced ? 1 + 0.32 * sin(progress * .pi) : 1)
                Text(verbatim: target.hop.operation).font(.custom("Figtree-SemiBold", size: 13.5))
                    .lineLimit(2).minimumScaleFactor(0.78).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if otherRun { Image(systemName: "minus").imageScale(.small) }
            }
            .padding(.horizontal, 7)
            .frame(width: box.width, height: box.height)
            .foregroundStyle(active ? .white : seen ? ink.accent : SketchInk.pencil)
            .background(active ? color : SketchInk.paper, in: card)
            .overlay(card.strokeBorder(active ? color : (seen ? color : SketchInk.pencil).opacity(seen ? 0.55 : 0.26),
                                       style: StrokeStyle(lineWidth: 1, dash: otherRun ? [3, 3] : [])))
            .opacity(otherRun ? 0.53 : 1)
            .shadow(color: color.opacity(active ? 0.18 : 0), radius: 4, y: 2)
            .animation(reduced ? nil : .easeOut(duration: 0.22), value: active)
            .contentShape(card)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityLabel("\(target.after ? "After" : "Before"), \(target.hop.operation), \(target.hop.value)")
        .help("Jump to \(target.after ? "After" : "Before") · \(target.hop.operation) · \(target.hop.value)")
    }

    private func illustration(_ part: Int) -> Sketchbook.Scene {
        let name = trace.parts[part].name.lowercased()
        if name.contains("backend") || name.contains("service") { return .init(.stack, "", "") }
        if name.contains("browser") || name.contains("chromium") { return .init(.window, "···", "") }
        if name.contains("actor") || name.contains("queue") || name.contains("pool") { return .init(.queue, "", "") }
        if name.contains("timer") || name.contains("watchdog") { return .init(.clock, "", "") }
        if name.contains("store") || name.contains("database") { return .init(.database, "", "") }
        if trace.points.contains(where: { $0.hop.part == part && $0.hop.kind == .check }) { return .init(.split, "", "") }
        return .init(.terminal, "", "")
    }
}
