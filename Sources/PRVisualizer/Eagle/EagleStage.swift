import PRCore
import SwiftUI

enum EagleZoom: Equatable {
    case follow, system, inside, part(Int)

    var partID: Int? {
        if case .part(let id) = self { return id }
        return nil
    }
}

struct EagleStage: View {
    let map: RepositoryMap
    let story: EagleScenario
    let trace: EagleTrace
    let files: [ChangedFile]
    let openFile: ((String) -> Void)?
    let compact: Bool
    @Binding var player: EaglePlayback
    @Binding var zoom: EagleZoom
    @Binding var picking: Bool
    @Environment(\.eagleInquiry) private var inquiry
    @Environment(DiagramQuestions.self) private var questions
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var idle: String?

    private var system: Bool {
        zoom == .system || (zoom == .follow && (player.index == 0 || player.finished(story)))
    }

    private var progress: Double { reduced ? 1 : player.transferProgress(story) }

    var body: some View {
        let point = trace.current(for: player)
        VStack(alignment: .leading, spacing: 2) {
            if let point {
                if picking, let inquiry { pickHint(location(for: point), inquiry) }
                else { navigation(location(for: point)) }
                if !system && !player.finished(story) {
                    EagleContext(story: story, map: map, point: point, compact: compact) { step in
                        player.seek(step, in: story)
                        zoom = .inside
                    }
                }
            }
            Group {
                if let point, !system, let part = zoom.partID {
                    EaglePartView(trace: trace, part: part, point: point, files: files, openFile: openFile) {
                        player.seek($0, in: story)
                    }
                } else if let point, !system {
                    EagleInterior(trace: trace, point: point, progress: progress, compact: compact) { part in
                        select(part, near: point)
                    } seek: { destination in
                        player.seek(destination, in: story)
                    }
                } else {
                    EagleBoard(map: map, trail: player.trail(story),
                               ink: player.index >= story.before.count ? .after : .before,
                               progress: point?.offset == 0 ? progress : 1, compact: compact,
                               expandable: Set(trace.points.map(\.node)), select: reveal)
                        .padding(.top, 6)
                }
            }
            .transition(reduced ? .identity : .scale(scale: 0.965).combined(with: .opacity))
            if let idle { Text("\(idle) stays idle in both runs.").font(.callout) }
        }
        .animation(reduced ? nil : .easeInOut(duration: 0.24), value: system)
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: zoom.partID)
        .onChange(of: player.index) { idle = nil }
        .onChange(of: player.running) { if player.running { idle = nil } }
    }

    private func location(for point: EagleTrace.Point) -> EagleTrace.Point {
        guard let part = zoom.partID else { return point }
        return trace.occurrence(part: part, near: point) ?? point
    }

    private func select(_ part: Int, near point: EagleTrace.Point) {
        player.pause()
        idle = nil
        zoom = .part(part)
        if let target = trace.occurrence(part: part, near: point), target != point {
            player.seek(target, in: story)
        }
    }

    private func navigation(_ point: EagleTrace.Point) -> some View {
        let name = map.components[point.node].name
        let plane = map.planes.first { $0.components.contains(map.components[point.node]) }
        return HStack(spacing: 7) {
            Button {
                player.pause()
                zoom = .system
                idle = nil
            } label: {
                HStack(spacing: 5) {
                    locator(point.node)
                    Text("System")
                }
            }
            .foregroundStyle(SketchInk.after.accent).help("Zoom out to the full map (⌘0)")
            .keyboardShortcut("0")
            separator
            if zoom.partID == nil, let plane {
                Text(verbatim: plane.name).foregroundStyle(SketchInk.pencil.opacity(0.72))
                separator
            }
            Button {
                player.pause()
                idle = nil
                zoom = .inside
            } label: {
                HStack(spacing: 4) {
                    if system { Image(systemName: "plus.magnifyingglass") }
                    Text(verbatim: name)
                }
            }
            .foregroundStyle(SketchInk.after.accent).keyboardShortcut("1")
            .help("Zoom into \(name) (⌘1)")
            if let part = zoom.partID {
                separator
                Text(verbatim: trace.parts[part].name).fontWeight(.bold)
            }
            Spacer(minLength: 0)
            Menu {
                ForEach(trace.parts.indices, id: \.self) { part in
                    Button(trace.parts[part].name) {
                        select(part, near: point)
                    }
                }
            } label: {
                Text("Parts")
            }
            .menuStyle(.borderlessButton).fixedSize().help("Compare a part across both runs")
            if inquiry != nil {
                Button {
                    player.pause()
                    picking = true
                } label: {
                    Label("Point & ask", systemImage: "cursorarrow.click")
                        .padding(.horizontal, 10).frame(height: 28)
                        .foregroundStyle(SketchInk.start.accent)
                        .background(SketchInk.start.wash.opacity(0.55), in: Capsule())
                        .contentShape(Capsule())
                }
                .fixedSize().keyboardShortcut("k", modifiers: [.option, .command])
                .help("Pick a component, part or operation to ask about (⌥⌘K)")
            }
            Button {
                idle = nil
                zoom = zoom == .follow ? (system ? .system : .inside) : .follow
            } label: {
                Label("Follow", systemImage: zoom == .follow ? "location.fill" : "location")
                    .foregroundStyle(zoom == .follow ? SketchInk.after.accent : SketchInk.pencil)
                    .padding(.horizontal, 10).frame(height: 28)
                    .background(SketchInk.after.wash.opacity(zoom == .follow ? 0.52 : 0), in: .capsule)
            }.fixedSize()
                .accessibilityAddTraits(zoom == .follow ? .isSelected : [])
                .help("Follow the active component automatically during playback")
        }
        .font(.custom("Figtree-SemiBold", size: 13.5)).buttonStyle(.plain)
        .lineLimit(1).truncationMode(.middle)
    }

    private func pickHint(_ point: EagleTrace.Point, _ inquiry: EagleInquiry) -> some View {
        let current: EagleTarget = system ? .component(point.node) : zoom.partID.map(EagleTarget.part) ?? .operation(point)
        let name = system ? map.components[point.node].name : zoom.partID.map { trace.parts[$0].name } ?? point.hop.operation
        return HStack(spacing: 8) {
            Image(systemName: "cursorarrow.click")
            Text(system ? "Pick a component or step" : "Pick a part, operation or step").fixedSize()
            Spacer(minLength: 0)
            Button("Ask about \(name)") { inquiry.ask(current) }
                .keyboardShortcut(questions.selection == nil ? .defaultAction : nil)
                .lineLimit(1).truncationMode(.middle)
            Button("Cancel") { picking = false }
                .keyboardShortcut(questions.selection == nil ? .cancelAction : nil)
                .fixedSize()
        }
        .font(.custom("Figtree-SemiBold", size: 14)).foregroundStyle(SketchInk.start.accent)
        .frame(height: 28)
    }

    private var separator: some View {
        Image(systemName: "chevron.right").font(.system(size: 10)).opacity(0.5).accessibilityHidden(true)
    }

    private func locator(_ node: Int) -> some View {
        let current = map.components[node]
        return Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            ForEach(0..<2, id: \.self) { row in
                GridRow {
                    ForEach(0..<2, id: \.self) { col in
                        let index = 2 * row + col
                        let active = map.planes.indices.contains(index) && map.planes[index].components.contains(current)
                        RoundedRectangle(cornerRadius: 2).fill(SketchInk.after.accent.opacity(active ? 1 : 0.22))
                            .frame(width: 9, height: 6)
                    }
                }
            }
        }.accessibilityHidden(true)
    }

    private func reveal(_ node: Int) {
        player.pause()
        idle = nil
        let targets = trace.points.filter { $0.node == node }
        let after = player.index >= story.before.count
        if let target = targets.first(where: { $0.after == after }) ?? targets.first {
            if player.finished(story) || trace.current(for: player)?.node != node {
                player.seek(target, in: story)
            }
            zoom = .inside
        } else if let inquiry {
            inquiry.ask(.component(node))
        } else {
            idle = map.components[node].name
        }
    }
}
