import PRCore
import SwiftUI

struct EagleWalkthrough<Heading: View>: View {
    let map: RepositoryMap
    let story: EagleScenario
    let files: [ChangedFile]
    let trace: EagleTrace
    let openFile: ((String) -> Void)?
    @ViewBuilder var heading: () -> Heading
    @State var player: EaglePlayback
    @State var zoom: EagleZoom
    @State private var picking = false
    @Environment(DiagramQuestions.self) private var questions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(map: RepositoryMap, story: EagleScenario, files: [ChangedFile] = [], openFile: ((String) -> Void)?,
         @ViewBuilder heading: @escaping () -> Heading, player: EaglePlayback = .init(), zoom: EagleZoom = .follow) {
        self.map = map
        self.story = story
        self.files = files
        self.openFile = openFile
        self.heading = heading
        self.trace = EagleTrace(story)
        _player = State(initialValue: player)
        _zoom = State(initialValue: zoom)
    }

    private var after: Bool { player.index >= story.before.count }
    private var finished: Bool { player.finished(story) }
    private var ink: SketchInk { after ? .after : .before }
    private var step: EagleScenario.Step { player.steps(story)[player.position(story)] }

    var body: some View {
        GeometryReader { area in
            let compact = area.size.height < 600
            ScrollViewReader { proxy in
                ScrollView {
                    page(compact: compact, width: area.size.width)
                }
                .onChange(of: questions.eagleFocus?.target) { _, target in
                    if let target { proxy.scrollTo(target) }
                }
                .onChange(of: area.size.height) { old, new in
                    if new < old, let target = questions.eagleFocus?.target { proxy.scrollTo(target) }
                }
            }
        }
        .environment(\.eagleInquiry, openFile == nil ? nil : EagleInquiry(
            picking: picking, selected: questions.eagleFocus?.target, ask: ask
        ))
        .background(SketchInk.paper)
        .foregroundStyle(SketchInk.pencil)
        .environment(\.colorScheme, .light)
        .onChange(of: finished) {
            if finished, zoom == .follow, let part = trace.comparisonPart { zoom = .part(part) }
        }
        .onChange(of: questions.selection) {
            picking = false
            if questions.selection != nil { player.pause() }
        }
        .onChange(of: player.running) { if player.running { picking = false } }
        .task(id: player.running) {
            guard player.running else { return }
            let clock = ContinuousClock()
            var last = clock.now
            while player.running, !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(reduceMotion ? 150 : 40)) }
                catch { return }
                let now = clock.now
                player.advance((now - last) / .seconds(1), in: story)
                last = now
            }
        }
    }

    private func page(compact: Bool, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 9) {
            HStack(spacing: 10) { heading() }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: story.title)
                    .font(.custom("Figtree-Bold", size: compact ? 23 : 27))
                    .tracking(-0.6).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: story.setup).font(.custom("Figtree-Medium", size: 15))
                    .foregroundStyle(SketchInk.pencil.opacity(0.84))
                    .fixedSize(horizontal: false, vertical: true)
            }
            transport
            EagleStage(map: map, story: story, trace: trace, files: files, openFile: openFile,
                       compact: compact, player: $player, zoom: $zoom, picking: $picking)
            if finished { comparison } else { narration }
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text("Edge case").font(.custom("CaveatRoman-Bold", size: 21)).fixedSize()
                    .foregroundStyle(SketchInk.before.accent)
                    .background(SketchMarker().fill(SketchInk.before.marker.opacity(0.65)))
                Text(verbatim: story.edgeCase).font(.custom("Figtree-Medium", size: 14))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let openFile {
                FileLinks(paths: story.files) { path in
                    player.pause()
                    openFile(path)
                }
                .foregroundStyle(SketchInk.after.accent)
            }
        }
        .frame(width: min(1010, max(320, width - 44)), alignment: .leading)
        .frame(maxWidth: .infinity).padding(.top, compact ? 9 : 13).padding(.bottom, 20)
    }

    private var transport: some View {
        HStack(spacing: 6) {
            Button {
                if zoom.partID != nil || finished { zoom = .follow }
                player.toggle(in: story)
            } label: {
                Label(finished ? "Replay" : player.running ? "Pause" : player.index == 0 ? "Play" : "Resume",
                      systemImage: finished ? "arrow.counterclockwise" : player.running ? "pause.fill" : "play.fill")
                    .font(.custom("Figtree-Bold", size: 14)).foregroundStyle(.white)
                    .frame(width: 94, height: 33)
                    .background(SketchInk.after.accent, in: .rect(cornerRadius: 9))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).keyboardShortcut("p", modifiers: [.option, .command])
            .help("Play both runs, pause or replay (⌥⌘P)")
            IconButton(title: "Previous operation", systemImage: "chevron.left") { move(-1) }
                .disabled(player.index == 0 && (trace.current(for: player)?.offset ?? 0) == 0)
                .keyboardShortcut(.leftArrow, modifiers: .option)
                .help("Previous operation (⌥←)")
            timeline("Before", start: 0, steps: story.before, color: .before)
                .padding(.trailing, 6)
            timeline("After", start: story.before.count, steps: story.after, color: .after)
            IconButton(title: "Next operation", systemImage: "chevron.right") { move(1) }
                .disabled(finished).keyboardShortcut(.rightArrow, modifiers: .option)
                .help("Next operation (⌥→)")
            Button("Compare") { seek(story.before.count + story.after.count) }
                .font(.custom("Figtree-SemiBold", size: 14)).fixedSize().buttonStyle(.plain)
                .disabled(finished).help("Jump to both outcomes").padding(.trailing, 6)
            Picker("Speed", selection: $player.speed) {
                ForEach([0.5, 1, 1.5, 2], id: \.self) { speed in
                    Text("\(speed.formatted())×").tag(speed)
                }
            }
            .pickerStyle(.menu).labelsHidden().fixedSize().controlSize(.small)
        }
    }

    private func timeline(_ title: String, start: Int, steps: [EagleScenario.Step], color: SketchInk) -> some View {
        HStack(spacing: 4) {
            Button(title) { seek(start) }
                .font(.custom("Figtree-Bold", size: 14)).fixedSize()
                .foregroundStyle(color.accent).padding(.trailing, 3)
                .help("Jump to \(title.lowercased()) the PR")
            ForEach(steps.indices, id: \.self) { offset in
                let index = start + offset
                let active = player.index == index
                let name = "\(title) \(offset + 1) · \(steps[offset].action)"
                EagleButton(target: .step(index), name: name, hint: "Jump to \(name)") {
                    seek(index)
                } label: {
                    GeometryReader { region in
                        Capsule().fill(color.accent.opacity(active ? 0.35 : 0.14))
                            .overlay(alignment: .leading) {
                                let ratio = player.index > index ? 1 : active ? max(0.1, player.fraction) : 0
                                Capsule().fill(color.accent).frame(width: region.size.width * ratio)
                            }
                    }
                    .frame(height: active ? 9 : 5).frame(height: 27).contentShape(Rectangle())
                }
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .buttonStyle(.plain)
    }

    private var narration: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 9) {
                Text("\(after ? "AFTER" : "BEFORE")  \(player.position(story) + 1)/\(player.steps(story).count)")
                    .font(.system(size: 11, weight: .bold, design: .rounded)).tracking(0.6)
                    .foregroundStyle(ink.accent).fixedSize()
                Text(verbatim: step.action).font(.custom("Figtree-Bold", size: 17))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(verbatim: step.signal).font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(ink.accent).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(ink.wash.opacity(0.72), in: .rect(cornerRadius: 6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if openFile != nil {
                let current = step
                DiagramText(current.detail, font: NSFont(name: "Figtree-Medium", size: 15) ?? .systemFont(ofSize: 15),
                            color: NSColor(SketchInk.pencil)) { [story, map] phrase in
                    story.focus(phrase, map: map, action: current.action)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(verbatim: step.detail).font(.custom("Figtree-Medium", size: 15))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let point = trace.current(for: player) {
                HStack(spacing: 6) {
                    Text("\(point.offset + 1)/\(step.route.count)").monospacedDigit()
                    Image(systemName: point.hop.kind.glyph)
                    Text(verbatim: trace.parts[point.hop.part].name)
                    Image(systemName: "chevron.right").font(.system(size: 9))
                    Text(verbatim: point.hop.operation)
                    Spacer(minLength: 0)
                    Text(verbatim: point.hop.value).font(.system(size: 12, weight: .medium, design: .monospaced))
                }
                .lineLimit(1).minimumScaleFactor(0.8)
                .font(.custom("Figtree-SemiBold", size: 13.5)).foregroundStyle(ink.accent)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ink.wash.opacity(0.29), in: .rect(cornerRadius: 11))
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 10) {
                outcome("Before", story.before.last?.signal ?? "", .before)
                Image(systemName: "arrow.right").foregroundStyle(SketchInk.pencil.opacity(0.6))
                outcome("After", story.after.last?.signal ?? "", .after)
            }
            Text(verbatim: story.change).font(.custom("Figtree-SemiBold", size: 16))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func outcome(_ label: String, _ signal: String, _ color: SketchInk) -> some View {
        HStack(spacing: 9) {
            Text(label).font(.custom("CaveatRoman-Bold", size: 21))
            Text(verbatim: signal).font(.custom("Figtree-Bold", size: 15))
        }
        .foregroundStyle(color.accent).frame(maxWidth: .infinity)
        .padding(.vertical, 5).background(color.wash.opacity(0.55), in: .rect(cornerRadius: 9))
    }

    private func ask(_ target: EagleTarget) {
        player.pause()
        picking = false
        questions.select(EagleFocus(target, story: story, map: map, trace: trace))
    }

    private func seek(_ index: Int) {
        if zoom.partID != nil || index >= story.before.count + story.after.count { zoom = .follow }
        player.seek(index, in: story)
    }

    private func move(_ delta: Int) {
        if zoom.partID != nil { zoom = .inside }
        player.move(delta, in: story, trace: trace)
    }
}

extension EagleScenario {
    func focus(_ text: String, map: RepositoryMap, action: String, part: Int? = nil) -> DiagramSelection {
        let components = map.components
        func describe(_ steps: [Step]) -> String {
            steps.map { step in
                let route = step.route.map { "\(parts[$0.part].name).\($0.operation) → \($0.value)" }.joined(separator: ", ")
                return "\(components[step.node].name): \(step.action) (\(step.signal)). \(step.detail) \(route)"
            }
                .joined(separator: " → ")
        }
        return DiagramSelection(text: text, context: """
        \(title) \(setup)
        Selected event: \(action)
        Before: \(describe(before))
        After: \(describe(after))
        Edge case: \(edgeCase)
        \(change)
        """, files: part.map { [parts[$0].file] } ?? files)
    }
}
