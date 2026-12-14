import PRCore
import SwiftUI

enum SketchPlayback: Equatable {
    case playing(since: Date)
    case paused(at: TimeInterval)
    case finished

    static let interval = 1.12
    static let duration = 6.45

    var running: Bool {
        if case .playing = self { return true }
        return false
    }

    func elapsed(at date: Date) -> TimeInterval {
        switch self {
        case .playing(let start): min(Self.duration, max(0, date.timeIntervalSince(start)))
        case .paused(let time): time
        case .finished: Self.duration
        }
    }

    mutating func toggle(at date: Date) {
        switch self {
        case .playing: self = .paused(at: elapsed(at: date))
        case .paused(let time): self = .playing(since: date.addingTimeInterval(-time))
        case .finished: self = .playing(since: date)
        }
    }
}

struct SketchTrack: View {
    let story: Sketchbook
    let area: String
    let lane: Sketchbook.Lane
    let ink: SketchInk
    let height: CGFloat
    let time: TimeInterval
    @Environment(DiagramQuestions.self) private var questions

    var body: some View {
        let interval = SketchPlayback.interval
        HStack(alignment: .top, spacing: 0) {
            figure(story.start, color: .start, elapsed: time)
            arrow(time)
            figure(lane.action, color: ink, elapsed: time - interval)
            arrow(time - interval)
            figure(lane.outcome, color: ink, elapsed: time - 2 * interval, last: true)
        }
    }

    private func figure(_ scene: Sketchbook.Scene, color: SketchInk, elapsed: Double, last: Bool = false) -> some View {
        let phase = min(1, max(0, elapsed / 0.64))
        let hop = sin(phase * 1.6 * .pi) * sin(phase * .pi)
        let sweep = last ? elapsed / 0.46 : min(elapsed / 0.28, (1.05 - elapsed) / 0.26)
        let target = story.focus("\(scene.label) · \(scene.caption)", area: area)
        let active = questions.selection == target
        let shape = RoundedRectangle(cornerRadius: 12)
        return Button {
            questions.select(target)
        } label: {
            VStack(spacing: 1) {
                SketchPlate(scene: scene, ink: color).equatable()
                    .frame(height: height).rotationEffect(.degrees(-2.3 * hop)).offset(y: -5 * hop)
                Text(verbatim: scene.caption)
                    .font(.custom("CaveatRoman-Bold", size: min(26, height * 0.25)))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .background {
                        SketchMarker().fill(color.marker)
                            .scaleEffect(x: min(1, max(0, sweep)), anchor: .leading)
                    }
            }
            .frame(maxWidth: .infinity)
            .background(active ? color.wash.opacity(0.45) : .clear, in: shape)
            .overlay(shape.strokeBorder(active ? color.accent : .clear, lineWidth: 2))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Explain \(area), \(scene.caption), \(scene.label)")
        .accessibilityAddTraits(active ? .isSelected : [])
        .help("Ask about \(scene.label) · \(scene.caption)")
    }

    private func arrow(_ elapsed: Double) -> some View {
        let t = min(1, max(0, (elapsed - 0.36) / 0.74))
        let progress = t * t * (3 - 2 * t)
        return Canvas { context, size in
            let w = size.width, y = size.height * 0.52
            var path = Path()
            path.move(to: CGPoint(x: 1, y: y))
            path.addQuadCurve(to: CGPoint(x: w - 3, y: y - 1), control: CGPoint(x: w * 0.49, y: y - w * 0.22))
            let style = StrokeStyle(lineWidth: 2.3, lineCap: .round, lineJoin: .round)
            context.stroke(path, with: .color(ink.accent.opacity(0.2)), style: style)
            let trace = path.trimmedPath(from: 0, to: progress)
            context.stroke(trace, with: .color(ink.accent), style: style)
            if t > 0, t < 1, let point = trace.currentPoint {
                let r = min(1, min(t, 1 - t) * 7) * 4.5
                let bead = CGRect(x: point.x - r, y: point.y - r, width: 2*r, height: 2*r)
                context.fill(Path(ellipseIn: bead), with: .color(ink.accent))
            }
            var head = Path()
            head.move(to: CGPoint(x: w - 10, y: y - 11))
            head.addLine(to: CGPoint(x: w - 2, y: y - 1))
            head.addLine(to: CGPoint(x: w - 15, y: y + 4))
            context.stroke(head, with: .color(ink.accent.opacity(0.2 + 0.8 * progress)), style: style)
        }
        .frame(width: height * 0.88, height: height)
        .accessibilityHidden(true)
    }
}

struct SketchMarker: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for (index, point) in [(0.02, 0.60), (0.98, 0.53), (0.96, 0.68), (1.0, 0.84),
                               (0.92, 0.90), (0.17, 0.96), (0.0, 0.90), (0.04, 0.78)].enumerated() {
            let p = CGPoint(x: rect.width * point.0, y: rect.height * point.1)
            if index == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}
