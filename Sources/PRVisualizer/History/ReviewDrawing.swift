import PRCore
import SwiftUI

/// Draw the whole review independently of the visible scroll position, playback and open popovers.
struct ReviewDrawing: View {
    let visual: VisualResult
    let mode: VisualMode

    func render() -> CGImage? {
        let renderer = ImageRenderer(content: self.environment(DiagramQuestions()).environment(\.colorScheme, .light))
        renderer.scale = 2
        return renderer.cgImage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            switch visual {
            case .sketchbook(let story):
                title(story.question)
                track("Before", story, story.before, .before)
                track("After", story, story.after, .after)
                caption("Example", story.example, .start)
            case .eagle(let map, let story):
                title(story.title)
                Text(verbatim: story.setup).frame(width: 1040, alignment: .leading)
                route("Before", map, story.before, .before)
                route("After", map, story.after, .after)
                caption("Change", story.change, .start)
                caption("Edge case", story.edgeCase, .before)
            case .steps(let view):
                title(mode.label.title)
                Text(verbatim: view.summary).frame(width: 1040, alignment: .leading)
                if mode == .flow {
                    FlowDiagram(steps: view.steps, selected: -1, select: { _ in }, explain: { _ in }, exporting: true)
                        .fixedSize().frame(minWidth: 1040)
                }
                steps(view.steps)
            }
        }
        .font(.custom("Figtree-Medium", size: 17))
        .lineSpacing(3)
        .foregroundStyle(SketchInk.pencil)
        .frame(minWidth: 1040, alignment: .leading)
        .fixedSize()
        .padding(32)
        .background(SketchInk.paper)
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text).font(.custom("Figtree-Bold", size: 31)).frame(width: 1040, alignment: .leading)
    }

    private func caption(_ name: String, _ text: String, _ ink: SketchInk) -> some View {
        HStack(alignment: .top, spacing: 18) {
            Text(name).font(.custom("CaveatRoman-Bold", size: 26)).foregroundStyle(ink.accent)
                .background(SketchMarker().fill(ink.marker)).frame(width: 110, alignment: .leading)
            Text(verbatim: text).padding(.top, 6)
        }
        .frame(width: 1040, alignment: .leading)
    }

    private func track(_ label: String, _ story: Sketchbook, _ lane: Sketchbook.Lane, _ ink: SketchInk) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            caption(label, lane.explanation, ink)
            SketchTrack(story: story, area: label, lane: lane, ink: ink, height: 112, time: SketchPlayback.duration)
                .frame(width: 1040)
        }
    }

    private func route(_ label: String, _ map: RepositoryMap, _ steps: [EagleScenario.Step], _ ink: SketchInk) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            caption(label, steps.map(\.signal).joined(separator: "  →  "), ink)
            EagleBoard(map: map, trail: steps.map(\.node), ink: ink, progress: 1, select: { _ in })
            ForEach(steps.indices, id: \.self) { index in
                let step = steps[index]
                HStack(alignment: .top) {
                    Text(verbatim: step.action).foregroundStyle(ink.accent).frame(width: 280, alignment: .leading)
                    Text(verbatim: step.detail)
                }
            }
        }
        .frame(width: 1040)
    }

    private func steps(_ steps: [VisualStep]) -> some View {
        let order = mode == .impact ? ReviewPriority.allCases.reversed().flatMap { priority in
            steps.indices.filter { steps[$0].priority == priority }
        } : Array(steps.indices)
        let maximum = max(steps.map(\.files.count).max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(order, id: \.self) { i in
                let step = steps[i]
                HStack(alignment: .top, spacing: 18) {
                    if mode == .impact {
                        VStack(alignment: .leading) {
                            let count = step.files.count
                            Text("\(step.priority.rawValue.capitalized) · \(count) \(count == 1 ? "file" : "files")").font(.body)
                            Capsule().fill(step.priority.tint)
                                .frame(width: 130 * CGFloat(step.files.count) / CGFloat(maximum), height: 8)
                        }.frame(width: 138, alignment: .leading)
                    } else {
                        Text("\(i + 1)").font(.headline).foregroundStyle(SketchInk.after.accent).frame(width: 30, height: 30)
                            .background(SketchInk.after.wash, in: Circle())
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(verbatim: step.title).font(.custom("Figtree-Bold", size: 20))
                        Text(verbatim: step.detail)
                    }
                }
            }
        }.frame(width: 1040, alignment: .leading)
    }
}
