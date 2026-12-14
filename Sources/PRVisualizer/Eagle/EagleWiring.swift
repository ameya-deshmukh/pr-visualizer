import SwiftUI

/// Puts handoffs between columns. Non-neighbours use the clear rail above the part headings.
struct EagleWiring {
    struct Column: Identifiable {
        let id: Int
        let rect: CGRect
        let operations: [String]
        let ports: [CGRect]
    }

    struct Wire {
        let path: Path
        let tip: CGPoint
        let direction: CGFloat
    }

    let columns: [Column]

    init(trace: EagleTrace, point: EagleTrace.Point, size: CGSize) {
        let ids = trace.visibleParts(at: point)
        let gap = min(50, size.width * 0.056)
        let width = min(308, (size.width - gap * CGFloat(ids.count - 1) - 18) / CGFloat(ids.count))
        let start = (size.width - (width + gap) * CGFloat(ids.count) + gap) / 2
        columns = ids.enumerated().map { i, part in
            let rect = CGRect(x: start + (width + gap) * CGFloat(i), y: 13, width: width, height: size.height - 18)
            let operations = trace.operations(of: part, at: point)
            let space = rect.height - 86
            let pitch = min(42, space / CGFloat(operations.count))
            let top = rect.minY + 49 + (space - pitch * CGFloat(operations.count)) / 2
            let ports = operations.indices.map { index in
                CGRect(x: rect.minX + 16, y: top + CGFloat(index) * pitch + 2,
                       width: rect.width - 35, height: pitch - 4)
            }
            return Column(id: part, rect: rect, operations: operations, ports: ports)
        }
    }

    private func port(_ item: EagleTrace.Point) -> (Int, CGRect)? {
        guard let index = columns.firstIndex(where: { $0.id == item.hop.part }),
              let row = columns[index].operations.firstIndex(of: item.hop.operation) else { return nil }
        return (index, columns[index].ports[row])
    }

    func connect(_ from: EagleTrace.Point, _ to: EagleTrace.Point) -> Wire? {
        guard from.after == to.after, let (a, source) = port(from), let (b, target) = port(to),
              source != target else { return nil }
        let sign: CGFloat = a <= b ? 1 : -1
        let start = CGPoint(x: sign == 1 ? source.maxX : source.minX, y: source.midY)
        let direction = a == b ? -1 : sign
        let end = CGPoint(x: direction == 1 ? target.minX - 2 : target.maxX + 2, y: target.midY)
        var path = Path()
        path.move(to: start)
        if abs(a - b) < 2 {
            let reach = a == b ? 21 : (end.x - start.x) * 0.62
            path.addCurve(to: end, control1: CGPoint(x: start.x + reach, y: start.y),
                          control2: CGPoint(x: end.x + (a == b ? reach : -reach), y: end.y))
        } else {
            let x1 = start.x + sign * 34, x2 = end.x - sign * 34
            path.addQuadCurve(to: CGPoint(x: x1, y: start.y - 18), control: CGPoint(x: x1, y: start.y))
            path.addLine(to: CGPoint(x: x1, y: 20))
            path.addQuadCurve(to: CGPoint(x: x1 + sign * 14, y: 6), control: CGPoint(x: x1, y: 6))
            path.addLine(to: CGPoint(x: x2 - sign * 14, y: 6))
            path.addQuadCurve(to: CGPoint(x: x2, y: 20), control: CGPoint(x: x2, y: 6))
            path.addLine(to: CGPoint(x: x2, y: end.y - 18))
            path.addQuadCurve(to: end, control: CGPoint(x: x2, y: end.y))
        }
        return Wire(path: path, tip: end, direction: direction)
    }
}

struct EagleConnections: View {
    let layout: EagleWiring
    let visited: [EagleTrace.Point]
    let progress: CGFloat
    let ink: SketchInk

    var body: some View {
        Canvas { context, _ in
            for (from, to) in zip(visited, visited.dropFirst()).suffix(4) {
                guard let wire = layout.connect(from, to) else { continue }
                let current = to == visited.last
                let color = to.hop.kind == .stop ? Color(red: 0.8, green: 0.2, blue: 0.14) : ink.accent
                let stroke = current ? color : SketchInk.pencil.opacity(0.3)
                context.stroke(wire.path, with: .color(stroke.opacity(current ? 0.38 : 1)),
                               style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 4]))
                if current {
                    let path = wire.path.trimmedPath(from: 0, to: progress)
                    context.stroke(path, with: .color(stroke), style: StrokeStyle(lineWidth: 2.7, lineCap: .round))
                    if progress < 1, let dot = path.currentPoint {
                        for radius in [10.0, 5.0] {
                            let token = Path(ellipseIn: CGRect(x: dot.x - radius, y: dot.y - radius,
                                                               width: radius * 2, height: radius * 2))
                            context.fill(token, with: .color(stroke.opacity(radius == 10 ? 0.22 : 1)))
                            if radius == 5 { context.stroke(token, with: .color(.white), lineWidth: 1.4) }
                        }
                        continue
                    }
                }
                var tip = Path()
                let x = wire.tip.x - wire.direction * (current ? 6 : 4)
                let h: CGFloat = current ? 4.5 : 3
                tip.move(to: CGPoint(x: x, y: wire.tip.y - h))
                tip.addLine(to: wire.tip)
                tip.addLine(to: CGPoint(x: x, y: wire.tip.y + h))
                context.stroke(tip, with: .color(stroke), style: StrokeStyle(lineWidth: current ? 2.5 : 1.5,
                                                                            lineCap: .round, lineJoin: .round))
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
