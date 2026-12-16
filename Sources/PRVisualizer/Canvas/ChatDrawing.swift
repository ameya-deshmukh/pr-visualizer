import PRCore
import SwiftUI

/// The panel and the clipboard share the same pixels. The model supplies no drawing code.
struct ChatDrawing: View {
    let route: ChatRoute
    let layout: ChatLayout
    @Environment(\.colorScheme) private var scheme
    private var dark: Bool { scheme == .dark && layout.style != .sketchbook }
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
                if route.isExample {
                    Label("Hypothetical example", systemImage: "sparkles").font(.callout.weight(.semibold))
                        .foregroundStyle(tone(.outcome).color)
                }
                Text(verbatim: route.title).font(layout.style == .sketchbook ? .custom("CaveatRoman-Bold", size: 34) : .custom("Figtree-Bold", size: 25)).tracking(-0.4)
                Text(verbatim: route.takeaway).font(.custom("Figtree-Medium", size: 15))
                    .foregroundStyle(ink.opacity(0.8))
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 27).padding(.top, 25)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for index in route.cards.indices.dropFirst() {
                        let node = route.cards[index]
                        guard layout.style != .impact, let parent = node.parent else { continue }
                        var path = layout.link(from: parent, to: index)
                        guard let tip = path.currentPoint else { continue }
                        let a = layout.boxes[parent], b = layout.boxes[index]
                        if tip.y < b.minY {
                            path.move(to: CGPoint(x: tip.x - 5, y: tip.y - 6))
                            path.addLine(to: tip)
                            path.addLine(to: CGPoint(x: tip.x + 5, y: tip.y - 6))
                        } else {
                            let x = tip.x + (b.midX > a.midX ? -6 : 6)
                            path.move(to: CGPoint(x: x, y: tip.y - 5))
                            path.addLine(to: tip)
                            path.addLine(to: CGPoint(x: x, y: tip.y + 5))
                        }
                        context.stroke(path, with: .color(tone(node.kind).color.opacity(0.8)),
                                       style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                }
                ForEach(route.cards.indices, id: \.self) { index in
                    let rect = layout.boxes[index]
                    card(index).frame(width: rect.width, height: rect.height).position(x: rect.midX, y: rect.midY)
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

    @ViewBuilder
    private func card(_ index: Int) -> some View {
        let node = route.cards[index]
        let relation = route.isExample && layout.style != .walkthrough
            ? "\(index + 1) · \(node.relation)" : node.relation
        let (color, icon) = tone(node.kind)
        let shape = RoundedRectangle(cornerRadius: 15)
        if layout.style == .sketchbook {
            let ink: SketchInk = node.kind == .caution ? .before : node.kind == .outcome ? .after : .start
            VStack(spacing: 3) {
                Text(verbatim: relation).font(.custom("Figtree-Bold", size: 13)).foregroundStyle(ink.accent)
                SketchPlate(scene: node.scene, ink: ink).frame(height: 85)
                Text(verbatim: node.title).font(.custom("CaveatRoman-Bold", size: 21))
                    .lineLimit(2).background(SketchMarker().fill(ink.marker))
                if !layout.overview { detail(node) }
            }
            .multilineTextAlignment(.center).minimumScaleFactor(0.70)
        } else {
            Group {
                switch layout.style {
                case .impact: impact(node, relation: relation, color: color, files: layout.files[index])
                case .walkthrough:
                    HStack(alignment: .top, spacing: 12) {
                        Text(String(format: "%02d", index + 1)).font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(color)
                        description(node, relation: relation, color: color)
                    }
                case .eagle:
                    HStack(spacing: 10) {
                        Image(systemName: node.scene.drawing.symbol).font(.system(size: 19))
                            .frame(width: 42, height: 42).foregroundStyle(color)
                            .background(color.opacity(0.13), in: Circle())
                            .overlay(Circle().stroke(color.opacity(0.36)))
                        description(node, relation: relation, color: color)
                    }
                default:
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Image(systemName: icon).frame(width: 25, height: 25)
                                .background(color.opacity(0.13), in: Circle())
                            Text(verbatim: relation).lineLimit(1)
                            Spacer(minLength: 0)
                            if !node.replies.isEmpty {
                                Image(systemName: "quote.bubble")
                                Text("\(node.replies.count)").monospacedDigit().padding(.leading, -3)
                            }
                        }
                        .foregroundStyle(color).font(.system(size: 12, weight: .semibold))
                        title(node)
                        if !layout.overview { detail(node) }
                    }
                }
            }
            .minimumScaleFactor(0.68)
            .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(color.opacity(dark ? 0.09 : 0.045), in: shape)
            .background(paper, in: shape)
            .overlay(shape.strokeBorder(color.opacity(0.46), lineWidth: 1.4))
        }
    }

    private func title(_ node: ChatRoute.Card) -> some View {
        Text(verbatim: node.title).font(.custom("Figtree-Bold", size: 17)).lineLimit(2)
    }

    private func detail(_ node: ChatRoute.Card) -> some View {
        Text(verbatim: node.detail).font(.custom("Figtree-Medium", size: 13))
            .foregroundStyle(ink.opacity(0.82)).lineLimit(4)
    }

    private func description(_ node: ChatRoute.Card, relation: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(verbatim: relation).font(.system(size: 12, weight: .bold)).foregroundStyle(color).lineLimit(1)
            title(node)
            if !layout.overview { detail(node) }
        }
    }

    private func impact(_ node: ChatRoute.Card, relation: String, color: Color, files: Int) -> some View {
        let maximum = max(1, layout.files.max() ?? 0)
        return HStack(spacing: 16) {
            Text(verbatim: relation).font(.callout.weight(.semibold)).foregroundStyle(color).frame(width: 100)
            VStack(alignment: .leading, spacing: 4) {
                title(node)
                if !layout.overview { detail(node) }
            }
            Spacer(minLength: 0)
            Capsule().fill(color).frame(width: 100 * CGFloat(files) / CGFloat(maximum), height: 8)
                .frame(width: 100, alignment: .leading).background(color.opacity(0.12), in: Capsule())
            Text(files == 1 ? "1 cited file" : "\(files) cited files")
                .font(.callout.monospacedDigit()).frame(width: 80, alignment: .trailing)
        }
    }
}

private extension Sketchbook.Scene.Drawing {
    var symbol: String {
        switch self {
        case .window, .tabs: "macwindow"
        case .menu, .checklist: "checklist"
        case .keys: "keyboard"
        case .document, .receipt: "doc.text"
        case .stack, .queue: "square.stack.3d.up"
        case .folder: "folder"
        case .database: "cylinder.split.1x2"
        case .broadcast: "antenna.radiowaves.left.and.right"
        case .merge, .split: "arrow.triangle.branch"
        case .filter: "line.3.horizontal.decrease.circle"
        case .search: "magnifyingglass"
        case .clock: "clock"
        case .terminal: "terminal"
        case .lock: "lock"
        case .cloud: "cloud"
        }
    }
}
