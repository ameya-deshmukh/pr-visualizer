import PRCore
import SwiftUI

struct FlowDiagram: View {
    @Environment(\.studio) private var studio
    let steps: [VisualStep]
    let selected: Int
    let select: (Int) -> Void
    let explain: (Int) -> Void
    var exporting = false

    // References point backward, so one pass places each step after all its inputs.
    private var depths: [Int] {
        var depth: [Int] = []
        for step in steps {
            depth.append((step.dependsOn.map { depth[$0] }.max() ?? -1) + 1)
        }
        return depth
    }

    var body: some View {
        if exporting { graph(gap: 42, nodeWidth: 180) }
        else { canvas }
    }

    private var canvas: some View {
        GeometryReader { area in
            let gap = max(36, min(88, area.size.width * 0.07))
            let available = area.size.width - 44 - CGFloat(groups.count - 1) * gap
            let nodeWidth = min(220, max(168, available / CGFloat(groups.count)))
            ScrollViewReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    graph(gap: gap, nodeWidth: nodeWidth, minimum: area.size)
                }
                .onChange(of: selected, initial: true) { proxy.scrollTo(selected, anchor: .center) }
            }
        }
        .background {
            Canvas { context, size in
                var dots = Path()
                for x in stride(from: 9, to: size.width, by: 18) {
                    for y in stride(from: 9, to: size.height, by: 18) {
                        dots.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                    }
                }
                context.fill(dots, with: .color(.primary.opacity(0.14)))
            }
            .background(studio.accent.opacity(0.025))
        }
    }

    private var groups: [[Int]] {
        let depth = depths
        return (0...(depth.max() ?? 0)).map { level in
            steps.indices.filter { depth[$0] == level }
        }
    }

    private func graph(gap: CGFloat, nodeWidth: CGFloat, minimum: CGSize = .zero) -> some View {
        let groups = self.groups
        return HStack(spacing: gap) {
            ForEach(groups.indices, id: \.self) { column in
                VStack(spacing: 26) {
                    ForEach(groups[column], id: \.self) { index in
                        node(index, width: nodeWidth)
                            .anchorPreference(key: NodeBounds.self, value: .bounds) { [index: $0] }
                            .id(index)
                    }
                }
            }
        }
        .padding(22)
        .frame(minWidth: minimum.width, minHeight: minimum.height)
        .backgroundPreferenceValue(NodeBounds.self) { anchors in
            GeometryReader { content in
                links(anchors.mapValues { content[$0] }, depth: depths)
            }
        }
    }

    private func node(_ index: Int, width: CGFloat) -> some View {
        let active = index == selected
        let step = steps[index]
        let shape = RoundedRectangle(cornerRadius: 14)
        return Button { select(index) } label: {
            HStack(spacing: 10) {
                Text("\(index + 1)")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .frame(width: 26, height: 26)
                    .foregroundStyle(active ? studio.onAccent : studio.accent)
                    .background(active ? studio.onAccent.opacity(0.10) : studio.accent.opacity(0.11), in: Circle())
                VStack(alignment: .leading, spacing: 5) {
                    Text(step.title)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if let first = step.files.first {
                        HStack(spacing: 4) {
                            Text((first as NSString).lastPathComponent)
                                .fontDesign(.monospaced).lineLimit(1).truncationMode(.middle)
                            if step.files.count > 1 {
                                Text("+\(step.files.count - 1)").fixedSize()
                            }
                        }
                        .font(.caption).foregroundStyle(active ? studio.onAccent : .secondary)
                    }
                }
            }
            .foregroundStyle(active ? studio.onAccent : Color.primary)
            .padding(.horizontal, 12).padding(.vertical, 16)
            .frame(width: width, alignment: .leading)
            .background(active ? studio.accent : Color(nsColor: .controlBackgroundColor), in: shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.10)))
            .shadow(color: active ? studio.accent.opacity(0.24) : .black.opacity(0.07), radius: 5, y: 3)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .contextMenu { Button("Explain this change…") { explain(index) } }
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(step.detail)
    }

    private func links(_ frames: [Int: CGRect], depth: [Int]) -> some View {
        Canvas { context, _ in
            let top = (frames.values.lazy.map(\.minY).min() ?? 22) - 14
            for (index, step) in steps.enumerated() {
                guard let target = frames[index] else { continue }
                for input in step.dependsOn {
                    guard let source = frames[input] else { continue }
                    let active = index == selected || input == selected
                    let color = active ? studio.accent : .secondary.opacity(0.6)
                    let start = CGPoint(x: source.maxX, y: source.midY)
                    let end = CGPoint(x: target.minX - 2, y: target.midY)
                    let middle = (start.x + end.x) / 2
                    var path = Path()
                    path.move(to: start)
                    if depth[index] - depth[input] > 1 {
                        // An edge spanning several columns must bypass the intermediate nodes.
                        let a = CGPoint(x: start.x + 15, y: start.y)
                        let b = CGPoint(x: a.x, y: top)
                        let c = CGPoint(x: end.x - 15, y: top)
                        let d = CGPoint(x: c.x, y: end.y)
                        for (corner, next) in [(a, b), (b, c), (c, d), (d, end)] {
                            path.addArc(tangent1End: corner, tangent2End: next, radius: 8)
                        }
                        path.addLine(to: end)
                    } else {
                        path.addCurve(to: end, control1: CGPoint(x: middle, y: start.y),
                                      control2: CGPoint(x: middle, y: end.y))
                    }
                    path.move(to: CGPoint(x: end.x - 5, y: end.y - 4))
                    path.addLine(to: end)
                    path.addLine(to: CGPoint(x: end.x - 5, y: end.y + 4))
                    context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: active ? 2 : 1.5, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }
}

private struct NodeBounds: PreferenceKey {
    static var defaultValue: [Int: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, next in next }
    }
}
