import PRCore
import SwiftUI

struct SketchbookPage<Heading: View>: View {
    let story: Sketchbook
    let openFile: (String) -> Void
    @ViewBuilder let heading: () -> Heading
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playback = SketchPlayback.playing(since: .now)

    var body: some View {
        GeometryReader { area in
            let width = min(1040, area.size.width - 48)
            let height = min(116, max(74, min(width * 0.118, area.size.height * 0.144)))
            ScrollView {
                VStack(alignment: .leading, spacing: height * 0.15) {
                    HStack(spacing: 12) {
                        heading()
                        Spacer(minLength: 0)
                        if !reduceMotion { playbackButton }
                    }
                    Text(verbatim: story.question)
                        .font(.custom("Figtree-Bold", size: min(39, max(27, width * 0.039))))
                        .tracking(-0.9).fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled).accessibilityAddTraits(.isHeader)
                    sheet(height: height)
                    HStack(alignment: .top, spacing: 17) {
                        Text("Example").font(.custom("CaveatRoman-Bold", size: 26))
                            .foregroundStyle(SketchInk.start.accent).fixedSize()
                            .overlay(alignment: .bottom) {
                                Capsule().fill(SketchInk.start.accent.opacity(0.7)).frame(height: 2)
                            }
                            .rotationEffect(.degrees(-3))
                        prose(story.example, size: height < 80 ? 14 : 16).padding(.top, 5)
                    }
                    FileLinks(paths: story.files, openFile: openFile)
                        .foregroundStyle(SketchInk.after.accent).padding(.top, 4)
                }
                .frame(width: width, alignment: .leading)
                .frame(maxWidth: .infinity).padding(.top, 15).padding(.bottom, 24)
            }
        }
        .foregroundStyle(SketchInk.pencil)
        .background(Color(red: 0.988, green: 0.984, blue: 0.973))
        .environment(\.colorScheme, .light)
    }

    private var playbackButton: some View {
        let action = switch playback {
        case .playing: ("Pause", "pause")
        case .paused: ("Resume", "play")
        case .finished: ("Replay", "arrow.counterclockwise")
        }
        return Button { playback.toggle(at: .now) } label: {
            Label(action.0, systemImage: action.1).frame(width: 82)
                .font(.custom("Figtree-SemiBold", size: 14))
                .padding(.vertical, 6).padding(.horizontal, 5)
                .background(SketchInk.paper, in: .rect(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(SketchInk.pencil.opacity(0.2)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).fixedSize()
        .keyboardShortcut("p", modifiers: [.option, .command])
        .help("\(action.0) the sketch (⌥⌘P)")
    }

    private func sheet(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            lane("Before", story.before, .before, height: height, delay: 0.10)
            Canvas { context, size in
                var path = Path()
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: size.width, y: 0))
                context.stroke(path, with: .color(SketchInk.pencil.opacity(0.39)),
                               style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            }.frame(height: 1)
            lane("After", story.after, .after, height: height, delay: 0.10 + 3 * SketchPlayback.interval)
        }
        .padding(.horizontal, height * 0.25)
        .task(id: playback) {
            guard playback.running else { return }
            let remaining = SketchPlayback.duration - playback.elapsed(at: .now)
            if !reduceMotion { try? await Task.sleep(for: .seconds(remaining)) }
            if !Task.isCancelled { playback = .finished }
        }
        .background {
            Canvas { context, size in
                var dots = Path()
                for y in stride(from: 8.0, to: size.height, by: 17) {
                    for x in stride(from: 8.0, to: size.width, by: 17) {
                        dots.addEllipse(in: CGRect(x: x, y: y, width: 1.6, height: 1.6))
                    }
                }
                context.fill(dots, with: .color(SketchInk.start.accent.opacity(0.14)))
            }
            .background(SketchInk.paper)
            .clipShape(.rect(cornerRadius: 18))
            .shadow(color: .black.opacity(0.045), radius: 1, y: 3)
        }
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(SketchInk.pencil.opacity(0.16)))
    }

    private func lane(_ name: String, _ row: Sketchbook.Lane, _ ink: SketchInk,
                      height: CGFloat, delay: Double) -> some View {
        VStack(spacing: height * 0.055) {
            HStack(spacing: 15) {
                Text(name).font(.custom("CaveatRoman-Bold", size: min(36, height * 0.37)))
                    .foregroundStyle(ink.accent).fixedSize().padding(.horizontal, 5)
                    .background(SketchMarker().fill(ink.marker))
                    .rotationEffect(.degrees(-3))
                    .frame(width: height * 1.08, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                prose(row.explanation, size: min(18, max(14, height * 0.17)))
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !playback.running || reduceMotion)) { tick in
                let time = reduceMotion ? SketchPlayback.duration : playback.elapsed(at: tick.date)
                SketchTrack(start: story.start, lane: row, ink: ink, height: height, time: time - delay)
            }
        }
        .padding(.vertical, height * 0.13)
    }

    /// Support inline code without interpreting links, images or any other markup.
    private func prose(_ text: String, size: CGFloat) -> some View {
        let parts = text.components(separatedBy: "`")
        var result = AttributedString()
        for (i, part) in parts.enumerated() {
            var segment = AttributedString(part)
            if !i.isMultiple(of: 2) {
                if i < parts.count - 1 {
                    segment.font = .system(size: size * 0.88, design: .monospaced)
                    segment.backgroundColor = SketchInk.start.wash.opacity(0.36)
                } else {
                    result += AttributedString("`")
                }
            }
            result += segment
        }
        return Text(result).font(.custom("Figtree-Medium", size: size))
            .lineSpacing(2).foregroundStyle(SketchInk.pencil.opacity(0.91)).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
