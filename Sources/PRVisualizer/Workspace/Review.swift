import PRCore
import SwiftUI

private extension Harness {
    var name: String { self == .codex ? "Codex" : "Claude Code" }
}

private extension VisualMode {
    var label: (title: String, systemImage: String, help: String) {
        switch self {
        case .flow: ("Change map", "point.3.connected.trianglepath.dotted", "Trace how the changes fit together.")
        case .impact: ("Impact", "chart.bar.xaxis", "See which areas need the closest review.")
        case .walkthrough: ("Walkthrough", "list.number", "Review this PR one step at a time.")
        }
    }
}

struct Review: View {
    @Bindable var state: Workspace
    let pull: PullRequest
    @State private var inspecting: ChangedFile?
    @State private var missingHarness: Harness?

    private var actionTitle: String {
        if state.generated != nil { return "Regenerate" }
        return state.isSample ? "Run sample" : "Visualize"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading.padding(.horizontal, 22).padding(.top, 19)
            controls.padding(.horizontal, 22).padding(.top, 12)
            Divider()
            if let error = state.generationError {
                HStack {
                    Label(error, systemImage: "exclamationmark.triangle")
                    Spacer()
                    Button("Dismiss") { state.stopGeneration() }.buttonStyle(.borderless)
                }
                .padding(12).background(.orange.opacity(0.1))
            }
            Group {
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
                        Text("Creating your \(state.mode.label.title.lowercased()) with \(state.harness.name)…")
                            .font(.headline)
                        Text("Switching modes or PRs cancels this request.").foregroundStyle(.secondary)
                    }
                } else if let visual = state.visual {
                    VisualizationCanvas(mode: state.mode, visualization: visual) { path in
                        inspecting = state.files.first { $0.path == path }
                    }
                } else if state.files.isEmpty {
                    ContentUnavailableView("No files changed", systemImage: "doc")
                } else {
                    preview
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(item: $inspecting) { file in
            PatchViewer(files: state.files, selected: file)
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "folder").foregroundStyle(.secondary)
                Text(pull.repository).fontWeight(.medium).truncationMode(.middle)
                Text("#\(pull.number)").foregroundStyle(.secondary)
                if !state.isSample, let url = pull.url {
                    Link("Open on GitHub", destination: url).font(.callout)
                }
                Spacer()
                if state.isSample {
                    Text(state.generated == nil ? "Sample PR" : "Sample PR · \(state.harness.name)")
                        .font(.caption.weight(.medium)).foregroundStyle(.indigo)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.indigo.opacity(0.09), in: Capsule())
                }
            }.lineLimit(1)
            Text(pull.title).font(.system(size: 24, weight: .bold))
                .lineLimit(2).help(pull.title).textSelection(.enabled)
            HStack(spacing: 8) {
                Label(pull.isDraft ? "Draft" : "Open", systemImage: pull.isDraft ? "circle.dashed" : "arrow.triangle.pull")
                    .foregroundStyle(pull.isDraft ? Color.secondary : .green)
                    .fontWeight(.semibold).fixedSize()
                Text("@\(pull.author)").fontWeight(.medium)
                Group {
                    Text(pull.head).truncationMode(.middle)
                    Image(systemName: "arrow.right").font(.caption)
                    Text(pull.base).truncationMode(.middle)
                }.font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let first = state.files.first {
                    Button { inspecting = first } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "doc.on.doc")
                            Text(state.files.count == 1 ? "1 file" : "\(state.files.count) files").fixedSize()
                            Changes(files: state.files)
                        }
                    }
                    .buttonStyle(.borderless).fixedSize().help("Browse changed files (⌘D)")
                    .keyboardShortcut("d")
                }
            }.font(.callout).lineLimit(1)
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            ForEach(VisualMode.allCases, id: \.self) { mode in
                let active = state.mode == mode
                Button { state.mode = mode } label: {
                    Label(mode.label.title, systemImage: mode.label.systemImage)
                        .font(.system(size: 13, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? Color.indigo : .secondary)
                        .padding(.horizontal, 3).frame(height: 48)
                        .overlay(alignment: .bottom) {
                            Capsule().fill(active ? Color.indigo : .clear).frame(height: 2)
                        }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).fixedSize()
                .accessibilityAddTraits(active ? .isSelected : [])
                .help(mode.label.help)
            }
            Spacer(minLength: 0)
            Picker("Harness", selection: $state.harness) {
                ForEach(Harness.allCases, id: \.self) { harness in
                    Text(harness.name).tag(harness)
                }
            }.labelsHidden().fixedSize().help("Choose the local CLI")
            if state.generating {
                Button("Cancel") { state.stopGeneration() }.keyboardShortcut(.cancelAction)
            } else {
                Button(action: state.generate) {
                    Label(actionTitle, systemImage: "sparkles")
                        .padding(.horizontal, 4).padding(.vertical, 3)
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.return, modifiers: .command)
                .fixedSize().disabled(state.files.isEmpty)
                .help("Send the title, description and changed file excerpts to \(state.harness.name) (⌘Return)")
            }
        }
    }

    private func changeBar(_ file: ChangedFile, scale: CGFloat) -> some View {
        HStack(spacing: 0) {
            Rectangle().fill(.green).frame(width: 92 * CGFloat(file.additions) / scale)
            Rectangle().fill(.red).frame(width: 92 * CGFloat(file.deletions) / scale)
        }
        .frame(width: 92, height: 6, alignment: .leading)
        .background(.secondary.opacity(0.11))
        .clipShape(Capsule()).accessibilityHidden(true)
    }

    private var preview: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Label(state.mode.label.help, systemImage: state.mode.label.systemImage).font(.title3.weight(.semibold))
                Text("Visualize sends the PR title, description, file names and available patch excerpts to \(state.harness.name) through your local CLI. Your provider’s usage limits apply.")
                    .foregroundStyle(.secondary).lineSpacing(2)
                if missingHarness == state.harness {
                    Label("Install \(state.harness.name) or choose a different harness.", systemImage: "exclamationmark.circle")
                }
                if !pull.body.isEmpty {
                    DisclosureGroup("PR description") {
                        Text(pull.body).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                    }
                }
                Divider()
                HStack {
                    Text("Changed files").font(.headline)
                    Spacer()
                    Text("Lines added and removed").font(.caption).foregroundStyle(.secondary)
                }
                let largest = max(1, state.files.map { $0.additions + $0.deletions }.max() ?? 0)
                LazyVStack(spacing: 0) {
                    ForEach(state.files) { file in
                        Button { inspecting = file } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "doc.text").foregroundStyle(.secondary)
                                Text(file.path).font(.system(size: 12, design: .monospaced))
                                    .lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Changes(files: [file]).fixedSize()
                                changeBar(file, scale: CGFloat(largest))
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }.padding(.vertical, 10).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Divider().opacity(0.5)
                    }
                }
            }
            .padding(22)
        }
        .task(id: state.harness) { [harness = state.harness] in
            let available = await state.runner.isAvailable(harness)
            guard !Task.isCancelled, state.harness == harness else { return }
            missingHarness = available ? nil : harness
        }
    }
}

struct Changes: View {
    let files: [ChangedFile]
    var body: some View {
        HStack(spacing: 6) {
            Text("+\(files.reduce(0) { $0 + $1.additions })").foregroundStyle(.green)
            Text("−\(files.reduce(0) { $0 + $1.deletions })").foregroundStyle(.red)
        }.font(.system(size: 12, weight: .medium, design: .monospaced))
    }
}
