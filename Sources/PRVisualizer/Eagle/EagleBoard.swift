import PRCore
import SwiftUI

/// The two rows face a common channel so a route never crosses a component label.
struct EagleLayout {
    struct Group {
        let rect: CGRect
        let top: Bool
        let nodes: [Int]
    }
    let groups: [Group]
    let boxes: [CGRect]
    let height: CGFloat
    private let middle: CGFloat

    init(map: RepositoryMap, width: CGFloat, compact: Bool = false) {
        let width = max(width, 320)
        let half = (width - 18) / 2
        let row: CGFloat = compact ? 103 : 118
        let gap: CGFloat = compact ? 32 : 42
        let inset: CGFloat = compact ? 7 : 10
        let header: CGFloat = compact ? 32 : 35
        let split = map.planes.count > 2
        height = map.planes.count == 1 ? row + gap : row * 2 + gap
        middle = row + gap / 2
        var boxes: [CGRect] = [], groups: [Group] = []
        for (index, plane) in map.planes.enumerated() {
            let top = index < (split ? 2 : 1)
            let paired = split && (top || map.planes.count == 4)
            let rect = CGRect(x: paired && !index.isMultiple(of: 2) ? half + 18 : 0,
                              y: top ? 0 : row + gap, width: paired ? half : width, height: row)
            let count = plane.components.count
            let w = min(180, (rect.width - 24 - CGFloat(count - 1) * 10) / CGFloat(count))
            let first = rect.midX - (w * CGFloat(count) + CGFloat(count - 1) * 10) / 2
            groups.append(Group(rect: rect, top: top, nodes: Array(boxes.count..<(boxes.count + count))))
            for column in 0..<count {
                boxes.append(CGRect(x: first + CGFloat(column) * (w + 10), y: rect.minY + (top ? header : inset),
                                    width: w, height: row - header - inset))
            }
        }
        self.groups = groups
        self.boxes = boxes
    }

    func route(from: Int, to: Int) -> (path: Path, tip: CGPoint, direction: CGFloat) {
        let a = boxes[from], b = boxes[to]
        let down: CGFloat = a.midY < middle ? 1 : -1
        let up: CGFloat = b.midY < middle ? -1 : 1
        let start = CGPoint(x: a.midX, y: down == 1 ? a.maxY : a.minY)
        let tip = CGPoint(x: b.midX, y: up == 1 ? b.minY - 2 : b.maxY + 2)
        let sign: CGFloat = b.midX > a.midX ? 1 : -1
        let r = min(12, abs(a.midX - b.midX) / 2)
        var path = Path()
        path.move(to: start)
        if from == to {
            path.addCurve(to: tip, control1: CGPoint(x: a.midX + 46, y: middle + 8 * down),
                          control2: CGPoint(x: a.midX - 46, y: middle + 8 * down))
        } else {
            path.addLine(to: CGPoint(x: a.midX, y: middle - down * r))
            path.addQuadCurve(to: CGPoint(x: a.midX + sign * r, y: middle),
                              control: CGPoint(x: a.midX, y: middle))
            path.addLine(to: CGPoint(x: b.midX - sign * r, y: middle))
            path.addQuadCurve(to: CGPoint(x: b.midX, y: middle + up * r),
                              control: CGPoint(x: b.midX, y: middle))
            path.addLine(to: tip)
        }
        return (path, tip, up)
    }
}

struct EagleBoard: View {
    let map: RepositoryMap
    let trail: [Int]
    let ink: SketchInk
    let progress: CGFloat
    var compact = false
    var expandable = Set<Int>()
    var inspected: Int?
    let select: (Int) -> Void
    @Environment(\.eagleInquiry) private var inquiry

    private static let colors: [SketchInk] = [
        .start,
        .init(accent: Color(red: 0.47, green: 0.29, blue: 0.64),
              wash: Color(red: 0.91, green: 0.86, blue: 1), marker: Color(red: 0.89, green: 0.82, blue: 1)),
        .after, .before
    ]

    var body: some View {
        GeometryReader { geometry in
            let layout = EagleLayout(map: map, width: geometry.size.width, compact: compact)
            ZStack(alignment: .topLeading) {
                ForEach(layout.groups.indices, id: \.self) { i in
                    let group = layout.groups[i]
                    let rect = group.rect
                    let tone = Self.colors[i]
                    let plane = map.planes[i]
                    RoundedRectangle(cornerRadius: 16)
                        .fill(tone.wash.opacity(0.43))
                        .stroke(tone.accent.opacity(0.48), lineWidth: 1.4)
                        .frame(width: rect.width, height: rect.height)
                        .overlay(alignment: group.top ? .topLeading : .bottomLeading) {
                            Text(verbatim: plane.name)
                                .font(.custom("CaveatRoman-Bold", size: compact ? 20 : 22))
                                .foregroundStyle(tone.accent).lineLimit(1).minimumScaleFactor(0.8)
                                .padding(.horizontal, 5)
                                .background(SketchMarker().fill(tone.marker.opacity(0.9)))
                                .rotationEffect(.degrees(-1))
                                .padding(.horizontal, 12).padding(.vertical, 3)
                        }
                        .position(x: rect.midX, y: rect.midY)
                    ForEach(group.nodes, id: \.self) { node in
                        let box = layout.boxes[node]
                        component(map.components[node], id: node, tone: tone, box: box)
                            .position(x: box.midX, y: box.midY)
                    }
                }
                trace(layout).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .frame(height: EagleLayout(map: map, width: 680, compact: compact).height)
    }

    private func component(_ asset: RepositoryMap.Component, id: Int, tone: SketchInk, box: CGRect) -> some View {
        let active = inspected == id || trail.last == id
        let visited = trail.lastIndex(of: id)
        let shape = RoundedRectangle(cornerRadius: 9)
        let longLabel = CGFloat(asset.name.count) * 7 > box.width * 1.45
        let iconHeight = box.height - (longLabel ? 42 : 36)
        let hint = expandable.contains(id) ? "Zoom into \(asset.name)" : "Inspect \(asset.name)"
        return EagleButton(target: .component(id), name: asset.name, hint: hint) { select(id) } label: {
            VStack(spacing: 2) {
                SketchPlate(scene: asset.icon.scene, ink: active ? ink : tone).equatable()
                    .frame(width: 56, height: iconHeight)
                Text(verbatim: asset.name)
                    .font(.custom("Figtree-SemiBold", size: longLabel ? 11.5 : 13))
                    .lineLimit(longLabel ? 3 : 2).minimumScaleFactor(0.82).multilineTextAlignment(.center)
                    .padding(.horizontal, 4)
            }
            .frame(width: box.width, height: box.height)
            .foregroundStyle(active ? ink.accent : SketchInk.pencil)
            .background(active ? ink.wash.opacity(0.9) : SketchInk.paper, in: shape)
            .overlay(shape.strokeBorder(active ? ink.accent : tone.accent.opacity(0.33),
                                        lineWidth: active ? 2.3 : 1.05))
            .overlay(alignment: .topLeading) {
                if inquiry?.picking == true || inquiry?.selected == .component(id) {
                    Image(systemName: "bubble.left.fill").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(SketchInk.start.accent).padding(6)
                } else if expandable.contains(id) {
                    Image(systemName: "plus.magnifyingglass").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(SketchInk.after.accent).padding(5)
                }
            }
            .overlay(alignment: .topTrailing) {
                if let visited {
                    Text("\(visited + 1)").font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white).frame(width: 19, height: 19)
                        .background(ink.accent.opacity(active ? 1 : 0.65), in: Circle())
                        .offset(x: 3, y: -4)
                }
            }
            .shadow(color: (active ? ink.accent : SketchInk.pencil).opacity(active ? 0.13 : 0.055),
                    radius: active ? 4 : 1, y: 2)
            .contentShape(shape)
        }
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func trace(_ layout: EagleLayout) -> some View {
        Canvas { context, _ in
            for (i, target) in trail.enumerated().dropFirst() {
                guard trail[i - 1] != target else { continue }
                let link = layout.route(from: trail[i - 1], to: target)
                let active = i == trail.count - 1
                context.stroke(link.path, with: .color(ink.accent.opacity(active ? 0.45 : 0.28)),
                               style: StrokeStyle(lineWidth: 1.9, lineCap: .round, dash: [3, 5]))
                guard active else { continue }
                let path = link.path.trimmedPath(from: 0, to: progress)
                context.stroke(path, with: .color(ink.accent),
                               style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                if progress < 1, let point = path.currentPoint {
                    let token = Path(ellipseIn: CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10))
                    context.fill(token, with: .color(ink.accent))
                    context.stroke(token, with: .color(.white), lineWidth: 1.5)
                } else {
                    var head = Path()
                    let p = link.tip
                    head.move(to: CGPoint(x: p.x - 5, y: p.y - 7 * link.direction))
                    head.addLine(to: p)
                    head.addLine(to: CGPoint(x: p.x + 5, y: p.y - 7 * link.direction))
                    context.stroke(head, with: .color(ink.accent),
                                   style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }
}

extension RepositoryMap.Icon {
    var scene: Sketchbook.Scene {
        switch self {
        case .input: .init(.terminal, "run", "")
        case .route: .init(.split, "", "")
        case .clock: .init(.clock, "", "")
        case .model: .init(.cloud, "AI", "")
        case .worker: .init(.queue, "", "")
        case .browser: .init(.window, "···", "")
        case .database: .init(.database, "", "")
        case .file: .init(.document, "", "")
        case .screen: .init(.tabs, "", "")
        case .connection: .init(.broadcast, "", "")
        case .checks: .init(.checklist, "", "")
        case .gear: .init(.stack, "", "")
        }
    }
}
