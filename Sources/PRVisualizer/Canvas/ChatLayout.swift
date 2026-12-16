import PRCore
import SwiftUI

/// Coordinates are shared by the renderer, playback, hit targets and PNG export.
struct ChatLayout {
    let style: VisualMode
    let overview: Bool
    let boxes: [CGRect]
    let size: CGSize
    let files: [Int]

    init(_ route: ChatRoute, style: VisualMode = .flow, overview: Bool = false, turns: [DiagramTurn] = []) {
        self.style = style
        self.overview = overview
        let cards = route.cards
        let counts = cards.map { card in
            Set(card.replies.compactMap { turns.indices.contains($0 - 1) ? turns[$0 - 1] : nil }
                .flatMap(\.response.files)).count
        }
        files = counts
        let cell: CGSize = switch style {
        case .sketchbook: CGSize(width: 222, height: overview ? 153 : 210)
        case .eagle: CGSize(width: 244, height: overview ? 76 : 134)
        case .flow: CGSize(width: 222, height: overview ? 92 : 154)
        case .impact: CGSize(width: 728, height: overview ? 64 : 101)
        case .walkthrough: CGSize(width: 322, height: overview ? 92 : 148)
        }
        let vertical = style == .eagle
        let column = cell.width + (vertical ? 30 : 52)
        let row = cell.height + (vertical ? 44 : 32)
        var frames = Array(repeating: CGRect(origin: .zero, size: cell), count: cards.count)
        if style == .impact {
            let order = route.isExample ? Array(cards.indices) : cards.indices.sorted { counts[$0] > counts[$1] }
            for (slot, i) in order.enumerated() {
                frames[i].origin.y = CGFloat(slot) * (cell.height + 10)
            }
        } else if cards.indices.dropFirst().allSatisfy({ cards[$0].parent == $0 - 1 }),
                  style == .walkthrough || cards.count > 3 {
            let columns = style == .walkthrough && cards.count != 3 ? 2 : 3
            for i in cards.indices {
                let line = i / columns
                let slot = line.isMultiple(of: 2) ? i % columns : columns - 1 - i % columns
                frames[i].origin = CGPoint(x: CGFloat(slot) * column, y: CGFloat(line) * row)
            }
        } else {
            var leaf: CGFloat = 0
            func place(_ index: Int, depth: CGFloat) -> CGFloat {
                let children = cards.indices.filter { cards[$0].parent == index }
                let positions = children.map { place($0, depth: depth + 1) }
                let offset: CGFloat
                if let first = positions.first, let last = positions.last {
                    offset = (first + last) / 2
                } else {
                    offset = leaf
                    leaf += 1
                }
                frames[index].origin = CGPoint(x: column * (vertical ? offset : depth), y: row * (vertical ? depth : offset))
                return offset
            }
            _ = place(0, depth: 0)
        }
        boxes = frames.map { $0.offsetBy(dx: 27, dy: 0) }
        size = CGSize(width: frames.reduce(0) { max($0, $1.maxX) } + 54,
                      height: frames.reduce(0) { max($0, $1.maxY) } + 25)
    }

    func link(from parent: Int, to index: Int) -> Path {
        let a = boxes[parent], b = boxes[index]
        var path = Path()
        if b.minY >= a.maxY && (a.midX == b.midX || style == .eagle) {
            let y = (a.maxY + b.minY) / 2
            path.move(to: CGPoint(x: a.midX, y: a.maxY))
            path.addCurve(to: CGPoint(x: b.midX, y: b.minY - 4), control1: CGPoint(x: a.midX, y: y),
                          control2: CGPoint(x: b.midX, y: y))
        } else {
            let right = b.midX > a.midX
            let x = (a.midX + b.midX) / 2
            path.move(to: CGPoint(x: right ? a.maxX : a.minX, y: a.midY))
            path.addCurve(to: CGPoint(x: right ? b.minX - 4 : b.maxX + 4, y: b.midY),
                          control1: CGPoint(x: x, y: a.midY), control2: CGPoint(x: x, y: b.midY))
        }
        return path
    }
}
