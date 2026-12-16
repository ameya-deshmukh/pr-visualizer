import SwiftUI

/// Play one root-to-leaf path. Alternatives must never look like consecutive events.
struct ChatPlayback: Equatable {
    private(set) var trail: [Int] = []
    private(set) var position = 0
    private(set) var running = false
    var current: Int? { trail.isEmpty ? nil : trail[position] }
    var finished: Bool { position == trail.count - 1 }

    init(_ route: ChatRoute, through index: Int = 0) {
        var path = [index]
        var cursor = index
        while let parent = route.cards[cursor].parent {
            path.append(parent)
            cursor = parent
        }
        trail = path.reversed()
        position = trail.count - 1
        cursor = index
        while let next = route.cards.firstIndex(where: { $0.parent == cursor }) {
            trail.append(next)
            cursor = next
        }
    }

    mutating func seek(_ target: Int) {
        position = max(0, min(target, trail.count - 1))
        running = false
    }

    mutating func toggle() {
        if finished { position = 0 }
        running.toggle()
    }

    mutating func advance() {
        guard running, !finished else { return }
        position += 1
        if finished { running = false }
    }
}

struct ChatCaption: View {
    let card: ChatRoute.Card
    let map: ChatMap

    var body: some View {
        let step = card.source.map { map.diagram.nodes[$0].title } ?? card.relation
        HStack(spacing: 12) {
            Text(verbatim: step).font(.callout.bold()).lineLimit(2)
                .frame(maxWidth: 190, alignment: .leading)
            Divider().frame(height: 26)
            Text(verbatim: card.detail).font(.callout).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading).help(card.detail)
            if let value = card.value {
                Text(verbatim: value).font(.callout.monospaced().weight(.medium))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(.tint.opacity(0.10), in: Capsule())
            }
        }.padding(.horizontal, 18).frame(height: 49)
    }
}

struct ChatTransport: View {
    let route: ChatRoute
    @Binding var player: ChatPlayback?
    let compact: Bool
    @State private var speed = 1.0

    var body: some View {
        let track = player ?? ChatPlayback(route)
        let label = track.running ? "Pause" : track.finished ? "Replay" : "Play"
        HStack(spacing: 6) {
            Button {
                var next = track
                next.toggle()
                player = next
            } label: {
                Label(label, systemImage: track.running ? "pause.fill" : track.finished ? "arrow.counterclockwise" : "play.fill")
                    .frame(width: 67)
            }
            .help("Play one path at a time. Select a card to change paths.")
            ReviewPager(index: track.position, count: track.trail.count, item: .step) { delta in
                var next = track
                next.seek(track.position + delta)
                player = next
            }
            if !compact {
                Picker("Speed", selection: $speed) {
                    ForEach([0.5, 1, 1.5, 2], id: \.self) { value in Text("\(value.formatted())×").tag(value) }
                }.labelsHidden().frame(width: 66).help("Playback speed")
            }
        }
        .fixedSize()
        .task(id: "\(track.current ?? -1)-\(track.running)-\(speed)") {
            guard track.running else { return }
            do {
                try await Task.sleep(for: .seconds(3.6 / speed))
                if !Task.isCancelled { player?.advance() }
            } catch is CancellationError { return }
            catch { player?.seek(track.position) }
        }
    }
}

struct ChatHighlight: View {
    let index: Int
    let route: ChatRoute
    let layout: ChatLayout
    @State private var traced = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let box = layout.boxes[index]
        let color = scheme == .dark && layout.style != .sketchbook ? Color.mint : SketchInk.after.accent
        ZStack(alignment: .topLeading) {
            if let parent = route.cards[index].parent, layout.style != .impact {
                ChatSignal(path: layout.link(from: parent, to: index), fraction: traced || reduced ? 1 : 0)
                    .foregroundStyle(color)
            }
            RoundedRectangle(cornerRadius: 15)
                .strokeBorder(color, lineWidth: 3)
                .background(color.opacity(0.07), in: .rect(cornerRadius: 15))
                .frame(width: box.width, height: box.height)
                .position(x: box.midX, y: box.midY)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .allowsHitTesting(false).accessibilityHidden(true)
        .onAppear {
            if !reduced { withAnimation(.easeInOut(duration: 0.75)) { traced = true } }
        }
    }
}

private struct ChatSignal: View, Animatable {
    let path: Path
    nonisolated var fraction: CGFloat
    nonisolated var animatableData: CGFloat {
        get { fraction }
        set { fraction = newValue }
    }

    var body: some View {
        let part = path.trimmedPath(from: 0, to: fraction)
        part.stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round))
        if fraction < 1, let end = part.currentPoint {
            Circle().frame(width: 10, height: 10).position(end)
        }
    }
}
