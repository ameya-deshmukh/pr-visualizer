import PRCore
import SwiftUI

extension Harness {
    var name: String { self == .codex ? "Codex" : "Claude Code" }
}

extension VisualMode {
    var illustrated: Bool { self == .sketchbook || self == .eagle }

    var label: (title: String, systemImage: String, help: String) {
        switch self {
        case .sketchbook: ("Sketchbook", "book.pages", "See what changes with a before-and-after example.")
        case .eagle: ("Eagle’s Eye", "bird", "Follow a request through the system and zoom into the parts that change.")
        case .flow: ("Change map", "point.3.connected.trianglepath.dotted", "Trace how the changes fit together.")
        case .impact: ("Impact", "chart.bar.xaxis", "See which areas need the closest review.")
        case .walkthrough: ("Walkthrough", "list.number", "Review this PR one step at a time.")
        }
    }
}

struct Review: View {
    @Bindable var state: Workspace
    let pull: PullRequest
    @Environment(\.studio) private var studio
    @State private var inspecting: ChangedFile?
    @State private var missingHarness: Harness?
    @State private var showingDetails = false
    @State private var showingExample = false
    @FocusState private var answeringTutor: Bool
    @FocusState private var editingDiagram: Bool
    var panes = PanePreferences()

    private var actionTitle: String {
        if state.generated != nil { return "Regenerate" }
        return state.isSample ? "Run sample" : "Visualize"
    }

    var body: some View {
        let visual = state.visual
        let illustrated = state.mode.illustrated && visual != nil
        VStack(alignment: .leading, spacing: 0) {
            if !illustrated && state.expandedPane == nil {
                heading(showFiles: true)
                    .padding(.horizontal, studio.compact ? 16 : 22).padding(.top, studio.compact ? 10 : 18)
            }
            controls(illustrated: illustrated)
                .padding(.horizontal, studio.compact ? 10 : 16)
                .padding(.vertical, studio.compact ? 8 : 12)
            if let error = state.generationError {
                HStack {
                    Label(error, systemImage: "exclamationmark.triangle")
                    Spacer()
                    Button("Dismiss") { state.cancelGeneration() }.buttonStyle(.borderless)
                }
                .padding(12).background(.orange.opacity(0.1))
            }
            GeometryReader { area in
                let expanded = state.expandedPane
                let footer: CGFloat = visual == nil || state.generating ? 0 : (studio.compact ? 42 : 48)
                let gap: CGFloat = studio.compact ? 8 : 12
                let tutor = PaneSize.tutor(panes.tutor, width: area.size.width, gap: gap)
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        VStack(spacing: 0) {
                            diagram(visual).frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                            if let visual, footer > 0 {
                                DiagramEditBar(workspace: state, visual: visual, editing: $editingDiagram)
                                    .frame(height: footer)
                            }
                        }
                        .studioPanel(cornerRadius: 16)
                        .clipShape(.rect(cornerRadius: 16))
                        .concealed(expanded == .chat, along: .vertical, size: area.size.height)
                        if let selection = state.questions.selection {
                            ExplanationBar(workspace: state, selection: selection,
                                           availableHeight: expanded == .chat ? area.size.height : max(0, area.size.height - footer),
                                           openFile: openFile, answeringTutor: answeringTutor || editingDiagram)
                                .id(selection)
                                .concealed(expanded == .diagram, along: .vertical, size: area.size.height)
                        }
                    }
                    .concealed(expanded == .tutor, along: .horizontal, size: area.size.width)
                    if state.tutor.presented {
                        if expanded == nil {
                            PaneDivider(name: "tutor", edge: .trailing, size: tutor, preferred: panes.$tutor)
                                .frame(width: gap)
                        }
                        TutorPanel(workspace: state, openFile: openFile, answering: $answeringTutor)
                            .frame(width: expanded == .tutor ? area.size.width : tutor.value)
                            .concealed(expanded == .chat || expanded == .diagram, along: .horizontal, size: tutor.value)
                    }
                }
            }.padding(.horizontal, studio.compact ? 10 : 16).padding(.bottom, studio.compact ? 8 : 14)
        }
        .background(studio.canvas)
        .environment(state.questions)
        .onChange(of: state.questions.selection) { state.expandedPane = nil }
        .onChange(of: state.tutor.presented) { state.expandedPane = nil }
        .onChange(of: state.expandedPane) {
            if state.expandedPane == .chat || state.expandedPane == .diagram { answeringTutor = false }
            if state.expandedPane == .chat || state.expandedPane == .tutor { editingDiagram = false }
        }
        .sheet(isPresented: $showingExample) { EagleExample() }
        .sheet(item: $inspecting) { file in
            PatchViewer(files: state.files, selected: file)
        }
    }

    @ViewBuilder private func diagram(_ visual: VisualResult?) -> some View {
        if state.loadingFiles {
            ProgressView("Loading changed files…")
        } else if let error = state.filesError {
            ContentUnavailableView {
                Label("Couldn’t load changes", systemImage: "wifi.exclamationmark")
            } description: { Text(error) } actions: {
                Button("Refresh") { state.refresh() }
            }
        } else if state.generating {
            VStack(spacing: 14) {
                ProgressView()
                Text(state.buildingMap ? "Building the map from repository filenames…" :
                        "Creating your \(state.mode.label.title.lowercased()) with \(state.harness.name)…")
                    .font(.headline)
                Text("Switching styles, harnesses or PRs cancels this request.").foregroundStyle(.secondary)
            }
        } else if let visual {
            switch visual {
            case .eagle(let map, let story):
                EagleWalkthrough(map: map, story: story, files: state.files, openFile: openFile) {
                    sketchHeading("Simulation · \(map.origin.label)",
                                  target: story.focus(story.title, map: map, action: "Overview"))
                }.id(story)
            case .sketchbook(let story):
                SketchbookPage(story: story, openFile: openFile) {
                    sketchHeading(story.topic, target: story.focus(story.topic, area: "Overview"))
                }.id(story)
            case .steps(let steps):
                VisualizationCanvas(mode: state.mode, visualization: steps, openFile: openFile).id(steps)
            }
        } else if state.files.isEmpty {
            ContentUnavailableView("No files changed", systemImage: "doc")
        } else {
            ScrollViewReader { scroll in preview(scroll) }
        }
    }

    private func openFile(_ path: String) {
        showingDetails = false
        inspecting = state.files.first { $0.path == path }
    }

    private func sketchHeading(_ topic: String, target: DiagramSelection) -> some View {
        HStack(spacing: 10) {
            Group {
                if !state.isSample, let url = pull.url {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Text("PR #\(pull.number)")
                            Image(systemName: "arrow.up.right").imageScale(.small)
                        }
                    }.help("Open \(pull.repository) #\(pull.number) on GitHub")
                } else {
                    Text("Sample PR #\(pull.number)")
                }
            }
            .font(.custom("Figtree-Bold", size: 15))
            .foregroundStyle(SketchInk.after.accent).fixedSize()
            Circle().fill(SketchInk.pencil.opacity(0.4)).frame(width: 4, height: 4)
            Text(verbatim: topic).font(.custom("Figtree-Medium", size: 15))
                .foregroundStyle(SketchInk.pencil.opacity(0.78)).lineLimit(1).help(topic)
            IconButton(title: "PR details", systemImage: "info.circle") { showingDetails = true }
                .help(pull.title)
                .popover(isPresented: $showingDetails) {
                    heading(showFiles: false).frame(width: 530).padding(20)
                }
            Spacer(minLength: 0)
            ExplainButton(target: target, overview: true)
            if state.isSample, state.mode == .sketchbook {
                QueueNavigation(state: state)
            }
        }
    }

    private func heading(showFiles: Bool) -> some View {
        VStack(alignment: .leading, spacing: studio.compact ? 5 : 8) {
            HStack(spacing: 7) {
                Image(systemName: "folder").foregroundStyle(studio.accent).accessibilityHidden(true)
                Text(verbatim: pull.repository).truncationMode(.middle).help(pull.repository)
                Text(verbatim: "#\(pull.number)").foregroundStyle(.secondary).monospacedDigit().fixedSize()
                Spacer(minLength: 0)
                if !state.isSample, let url = pull.url {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            Text("Open on GitHub")
                            Image(systemName: "arrow.up.right").imageScale(.small)
                        }.foregroundStyle(studio.accent)
                    }.fixedSize()
                } else if state.isSample {
                    Text(state.generated == nil ? "Sample PR" : "Sample PR · \(state.harness.name)")
                        .foregroundStyle(studio.accent).fixedSize()
                }
            }.font(.callout.weight(.medium)).lineLimit(1)
            Text(verbatim: pull.title).font(.system(size: studio.compact ? 19 : 22, weight: .bold))
                .lineLimit(2).help(pull.title).textSelection(.enabled)
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                Label(pull.isDraft ? "Draft" : "Open", systemImage: pull.isDraft ? "circle.dashed" : "arrow.triangle.pull")
                    .foregroundStyle(pull.isDraft ? Color.secondary : studio.accent)
                    .fontWeight(.semibold).fixedSize()
                Text(verbatim: "@\(pull.author)").fontWeight(.medium).help(pull.author)
                Divider().frame(height: 12)
                Group {
                    Text(verbatim: pull.head).truncationMode(.middle).help(pull.head)
                    Image(systemName: "arrow.right").font(.caption)
                    Text(verbatim: pull.base).truncationMode(.middle).help(pull.base)
                }.font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if showFiles { changedFiles }
            }.font(.callout).lineLimit(1)
        }
    }

    @ViewBuilder private var changedFiles: some View {
        if let first = state.files.first {
            Button { inspecting = first } label: {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 7) {
                        Image(systemName: "doc.on.doc")
                        Text(state.files.count == 1 ? "1 file" : "\(state.files.count) files")
                        Changes(files: state.files)
                    }.fixedSize()
                    Image(systemName: "doc.on.doc")
                        .frame(width: 28, height: 28).contentShape(Rectangle())
                }
            }
            .accessibilityLabel("Browse \(state.files.count) changed files")
            .tint(studio.accent)
            .buttonStyle(.borderless).help("Browse changed files (⌘D)")
            .keyboardShortcut("d")
        }
    }

    func controls(illustrated: Bool) -> some View {
        let canGenerateWithKeys = !editingDiagram && state.questions.selection == nil && !state.tutor.presented
        return HStack(spacing: state.mode == .eagle ? 4 : 8) {
            ReviewMenu(title: state.mode.label.title, icon: state.mode.label.systemImage) {
                Picker("Style", selection: $state.mode) {
                    ForEach(VisualMode.allCases, id: \.self) { mode in
                        Label(mode.label.title, systemImage: mode.label.systemImage).tag(mode)
                    }
                }.pickerStyle(.inline)
            }.help(state.mode.label.help)
            if state.mode == .eagle {
                ReviewMenu(title: "Map") {
                    if let map = state.repositoryMap {
                        Text("\(map.origin.label) · \(map.components.count) components")
                    }
                    if !state.isSample {
                        Button(state.repositoryMap == nil ? "Build repository map" : "Rebuild repository map",
                               action: state.rebuildMap)
                            .disabled(state.generating || state.revising)
                        Divider()
                    }
                    Button("Play sample run", systemImage: "play.rectangle") { showingExample = true }
                }
                .fixedSize().help("Manage this repository’s component map or try a sample run")
            }
            if state.expandedPane == nil || state.expandedPane == .diagram {
                ReviewExpandButton(workspace: state, pane: .diagram)
            }
            if (illustrated || state.expandedPane != nil) && !state.files.isEmpty {
                Divider().frame(height: 16)
                changedFiles
            }
            DiagramHistoryButton(workspace: state)
            Spacer(minLength: 0)
            Button {
                if state.tutor.presented { state.tutor.hide() }
                else { state.tutor.show(selection: state.questions.selection) }
            } label: {
                Label("Tutor", systemImage: state.tutor.presented ? "graduationcap.fill" : "graduationcap")
                    .font(.callout.weight(.semibold)).foregroundStyle(studio.accent)
                    .padding(.horizontal, 9).frame(height: 28)
                    .background(studio.accent.opacity(state.tutor.presented ? 0.14 : 0), in: .rect(cornerRadius: 10))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).fixedSize()
            .accessibilityLabel(state.tutor.presented ? "Hide Socratic tutor" : "Open Socratic tutor")
            .keyboardShortcut("t", modifiers: [.command, .option])
            .help("Toggle Socratic tutor (⌥⌘T)")
            ReviewMenu(title: state.harness.name) {
                Picker("Model provider", selection: $state.harness) {
                    ForEach(Harness.allCases, id: \.self) { harness in
                        Text(harness.name).tag(harness)
                    }
                }.pickerStyle(.inline)
            }.help("Choose the local CLI")
            if state.generating || state.revising {
                Button("Cancel") { state.cancelGeneration() }
                    .keyboardShortcut(state.expandedPane == nil && (state.generating || canGenerateWithKeys)
                                      ? .cancelAction : nil)
            } else {
                Button(action: state.generate) {
                    Label(actionTitle, systemImage: "sparkles")
                }
                .buttonStyle(PrimaryActionStyle(accent: studio.accent, foreground: studio.onAccent))
                .keyboardShortcut(canGenerateWithKeys ? KeyboardShortcut(.return, modifiers: .command) : nil)
                .fixedSize().disabled(state.files.isEmpty)
                .help("Send the title, description and changed file excerpts to \(state.harness.name)" +
                      (state.mode == .eagle ? " with the map’s component names" : "") +
                      (canGenerateWithKeys ? " (⌘Return)" : ""))
            }
        }
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, studio.compact ? 4 : 6)
        .studioGlass(cornerRadius: 17)
    }

    private func changeBar(_ file: ChangedFile, scale: CGFloat) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(StudioAccent.jade.color(dark: studio.dark)).frame(width: 92 * CGFloat(file.additions) / scale)
            Rectangle().fill(StudioAccent.rose.color(dark: studio.dark)).frame(width: 92 * CGFloat(file.deletions) / scale)
        }
        .frame(width: 92, height: 6, alignment: .leading)
        .background(.secondary.opacity(0.11))
        .clipShape(Capsule()).accessibilityHidden(true)
    }

    private func preview(_ scroll: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(state.mode.label.help).font(.title3.weight(.semibold))
                if state.mode == .eagle {
                    EaglePreview(state: state, scroll: scroll, showingExample: $showingExample)
                }
                Text("Visualize sends the PR title, description, file names and available patch excerpts to \(state.harness.name) through your local CLI. Your provider’s usage limits apply.")
                    .font(.callout).foregroundStyle(.secondary).lineSpacing(2)
                if missingHarness == state.harness {
                    Label("Install \(state.harness.name) or choose a different harness.", systemImage: "exclamationmark.circle")
                }
                if !pull.body.isEmpty {
                    DisclosureGroup("PR description") {
                        Text(verbatim: pull.body).textSelection(.enabled).lineSpacing(3)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    }
                }
                Divider().padding(.vertical, 3)
                HStack {
                    Text("Changed files").font(.title3.weight(.semibold))
                    Spacer()
                    Text("Lines added and removed").font(.caption).foregroundStyle(.secondary)
                }
                let largest = max(1, state.files.map { $0.additions + $0.deletions }.max() ?? 0)
                LazyVStack(spacing: 0) {
                    ForEach(state.files) { file in
                        Button { inspecting = file } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "doc.text").foregroundStyle(studio.accent)
                                Text(verbatim: file.path).font(.system(size: 12, design: .monospaced))
                                    .lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Changes(files: [file]).fixedSize()
                                changeBar(file, scale: CGFloat(largest))
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }.padding(.vertical, studio.rowInset).contentShape(Rectangle())
                        }.buttonStyle(.plain).help(file.path)
                        if file.id != state.files.last?.id { Divider().opacity(0.5) }
                    }
                }
            }
            .padding(studio.compact ? 14 : 20)
        }
        .task(id: state.harness) { [harness = state.harness] in
            let available = await state.runner.isAvailable(harness)
            guard !Task.isCancelled, state.harness == harness else { return }
            missingHarness = available ? nil : harness
        }
    }
}

struct PrimaryActionStyle: ButtonStyle {
    let accent: Color
    var foreground: Color = .white
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold).foregroundStyle(foreground)
            .padding(.horizontal, 12).frame(height: 31)
            .background(accent, in: .rect(cornerRadius: 12))
            .opacity(!enabled ? 0.45 : configuration.isPressed ? 0.78 : 1)
            .contentShape(Rectangle())
    }
}

struct Changes: View {
    let files: [ChangedFile]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 6) {
            Text("+\(files.reduce(0) { $0 + $1.additions })")
                .foregroundStyle(StudioAccent.jade.color(dark: scheme == .dark))
            Text("−\(files.reduce(0) { $0 + $1.deletions })")
                .foregroundStyle(StudioAccent.rose.color(dark: scheme == .dark))
        }.font(.system(size: 12, weight: .medium, design: .monospaced))
    }
}
