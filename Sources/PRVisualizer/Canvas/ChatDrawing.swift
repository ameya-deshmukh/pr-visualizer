import PRCore
import SwiftUI

/// Give each leaf a row and center its parent over that branch's full span.
struct ChatLayout {
    let boxes: [CGRect]
    let size: CGSize

    init(_ diagram: ChatDiagram) {
        var frames = Array(repeating: CGRect.zero, count: diagram.nodes.count)
        var row = 0
        func place(_ index: Int, depth: Int) -> CGFloat {
            let children = diagram.nodes.indices.filter { diagram.nodes[$0].parent == index + 1 }
            let heights = children.map { place($0, depth: depth + 1) }
            let y: CGFloat
            if let top = heights.first, let bottom = heights.last {
                y = (top + bottom) / 2
            } else {
                y = CGFloat(row) * 180
                row += 1
            }
            frames[index] = CGRect(x: 27 + CGFloat(depth) * 274, y: y, width: 222, height: 154)
            return y
        }
        _ = place(0, depth: 0)
        boxes = frames
        size = CGSize(width: frames.reduce(0) { max($0, $1.maxX) } + 27, height: CGFloat(row) * 180 + 2)
    }
}

/// The panel and the clipboard share the same pixels. The model supplies no drawing code.
struct ChatDrawing: View {
    let diagram: ChatDiagram
    let layout: ChatLayout
    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { scheme == .dark }
    private var paper: Color { dark ? Color(red: 0.09, green: 0.11, blue: 0.13) : SketchInk.paper }
    private var ink: Color { dark ? .white.opacity(0.94) : SketchInk.pencil }

    func render(_ appearance: ColorScheme) -> CGImage? {
        let renderer = ImageRenderer(content: environment(\.colorScheme, appearance))
        renderer.scale = 2
        return renderer.cgImage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: diagram.title).font(.custom("Figtree-Bold", size: 25)).tracking(-0.4)
                Text(verbatim: diagram.takeaway).font(.custom("Figtree-Medium", size: 15))
                    .foregroundStyle(ink.opacity(0.8))
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 27).padding(.top, 25)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for index in diagram.nodes.indices.dropFirst() {
                        let node = diagram.nodes[index]
                        let a = layout.boxes[node.parent - 1], b = layout.boxes[index]
                        let x = (a.maxX + b.minX) / 2
                        let end = CGPoint(x: b.minX - 4, y: b.midY)
                        var path = Path()
                        path.move(to: CGPoint(x: a.maxX, y: a.midY))
                        path.addCurve(to: end, control1: CGPoint(x: x + 7, y: a.midY),
                                      control2: CGPoint(x: x - 7, y: end.y))
                        path.move(to: CGPoint(x: end.x - 6, y: end.y - 5))
                        path.addLine(to: end)
                        path.addLine(to: CGPoint(x: end.x - 6, y: end.y + 5))
                        context.stroke(path, with: .color(tone(node.kind).color.opacity(0.8)),
                                       style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                }
                ForEach(diagram.nodes.indices, id: \.self) { index in
                    let rect = layout.boxes[index]
                    card(diagram.nodes[index], size: rect.size).position(x: rect.midX, y: rect.midY)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)
        }
        .frame(width: layout.size.width, alignment: .leading)
        .foregroundStyle(ink)
        .background {
            Canvas { context, size in
                var dots = Path()
                for x in stride(from: 10, to: size.width, by: 18) {
                    for y in stride(from: 10, to: size.height, by: 18) {
                        dots.addEllipse(in: CGRect(x: x, y: y, width: 1.4, height: 1.4))
                    }
                }
                context.fill(dots, with: .color(ink.opacity(0.11)))
            }
            .background(paper)
        }
    }

    private func tone(_ kind: ChatDiagram.Node.Kind) -> (color: Color, icon: String) {
        switch kind {
        case .subject: (dark ? .cyan : SketchInk.start.accent, "scope")
        case .action: (dark ? Color(red: 0.52, green: 0.74, blue: 1) : .indigo, "arrow.forward")
        case .decision: (dark ? Color(red: 0.8, green: 0.68, blue: 1) : Color(red: 0.46, green: 0.26, blue: 0.66), "arrow.triangle.branch")
        case .outcome: (dark ? .mint : SketchInk.after.accent, "flag.fill")
        case .caution: (dark ? .orange : SketchInk.before.accent, "exclamationmark.triangle.fill")
        }
    }

    private func card(_ node: ChatDiagram.Node, size: CGSize) -> some View {
        let (color, icon) = tone(node.kind)
        let shape = RoundedRectangle(cornerRadius: 15)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: icon).frame(width: 25, height: 25)
                    .background(color.opacity(0.13), in: Circle())
                Text(verbatim: node.relation).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Image(systemName: "quote.bubble")
                Text("\(node.replies.count)").monospacedDigit().padding(.leading, -3)
            }
            .foregroundStyle(color).font(.system(size: 12, weight: .semibold))
            Text(verbatim: node.title).font(.custom("Figtree-Bold", size: 17)).lineLimit(2)
            Text(verbatim: node.detail).font(.custom("Figtree-Medium", size: 13))
                .foregroundStyle(ink.opacity(0.82)).lineLimit(4)
        }
        .minimumScaleFactor(0.72)
        .padding(14).frame(width: size.width, height: size.height, alignment: .topLeading)
        .background(color.opacity(dark ? 0.09 : 0.045), in: shape)
        .background(paper, in: shape)
        .overlay(shape.strokeBorder(color.opacity(0.46), lineWidth: 1.4))
    }
}
