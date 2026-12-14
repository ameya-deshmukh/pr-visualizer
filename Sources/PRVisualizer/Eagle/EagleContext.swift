import PRCore
import SwiftUI

/// Keep the active run visible while the larger panel is zoomed into one of its stops.
struct EagleContext: View {
    let story: EagleScenario
    let map: RepositoryMap
    let point: EagleTrace.Point
    let compact: Bool
    let select: (Int) -> Void

    struct Visit: Identifiable, Equatable {
        let id, node: Int
    }

    /// Collapse only contiguous visits. Returning to a component later is significant.
    static func route(_ steps: [EagleScenario.Step], offset: Int) -> [Visit] {
        let visits = steps.enumerated().map { Visit(id: $0.offset + offset, node: $0.element.node) }
        var route: [Visit] = []
        for visit in visits where route.last?.node != visit.node { route.append(visit) }
        return route
    }

    var body: some View {
        let start = point.after ? story.before.count : 0
        let steps = point.after ? story.after : story.before
        let route = Self.route(steps, offset: start)
        let allInside = route.count == 1
        let stops = allInside ? steps.indices.map { Visit(id: start + $0, node: steps[$0].node) } : route
        let current = stops.last { $0.id <= point.step }
        let tone = point.after ? SketchInk.after : .before
        HStack(spacing: compact ? 4 : 7) {
            ForEach(stops) { visit in
                let asset = map.components[visit.node]
                let active = visit == current
                let name = allInside ? steps[visit.id - start].action : asset.name
                if visit.id != start {
                    Image(systemName: "arrow.right").font(.system(size: 11, weight: .medium))
                        .foregroundStyle(visit.id > point.step ? SketchInk.pencil.opacity(0.4) : tone.accent)
                }
                Button { select(visit.id) } label: {
                    HStack(spacing: 4) {
                        if !allInside && (!compact || stops.count < 5) {
                            SketchPlate(scene: asset.icon.scene, ink: active ? tone : .start)
                                .equatable().frame(width: 25, height: 20)
                        }
                        Text(verbatim: name).font(.custom("Figtree-SemiBold", size: 12.5))
                            .minimumScaleFactor(0.8).lineLimit(2)
                    }
                    .padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: compact ? 29 : 32)
                    .foregroundStyle(active ? tone.accent : SketchInk.pencil.opacity(visit.id > point.step ? 0.61 : 0.9))
                    .background(active ? tone.wash.opacity(0.76) : SketchInk.pencil.opacity(0.045),
                                in: .rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(tone.accent.opacity(active ? 0.69 : 0)))
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Jump to \(name), \(steps[visit.id - start].action)")
                .accessibilityAddTraits(active ? .isSelected : [])
                .help(steps[visit.id - start].detail)
            }
        }
        .buttonStyle(.plain).padding(.top, 3)
    }
}
