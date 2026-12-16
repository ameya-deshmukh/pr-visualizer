import PRCore
import SwiftUI

enum GuidePage: String, CaseIterable, Identifiable {
    case setup = "Setup"
    case examples = "Sample PRs"
    case shortcuts = "Shortcuts"

    var id: Self { self }
}

struct Guide: View {
    @State var page: GuidePage
    @Environment(\.studio) private var studio
    @State private var samples = Workspace(examplesOnly: true)
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 18) {
                Picker("Help", selection: $page) {
                    ForEach(GuidePage.allCases) { entry in Text(entry.rawValue).tag(entry) }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 360)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(samples.expandedPane == nil && samples.questions.selection == nil
                                      && !samples.tutor.presented ? .cancelAction : nil)
            }.padding(16)
            Divider()
            switch page {
            case .setup:
                SetupView { page = .examples }
            case .shortcuts:
                ShortcutsView()
            case .examples:
                examples
            }
        }
        .frame(width: page == .examples ? 900 : 560)
        .background(studio.canvas)
        .tint(studio.accent)
        .onAppear { samples.refresh() }
        .onDisappear { samples.stop() }
    }

    @ViewBuilder private var examples: some View {
        if let pull = samples.selected {
            HStack(spacing: 10) {
                Picker("Example", selection: Binding(get: { pull }, set: { samples.select($0) })) {
                    ForEach(samples.pulls) { item in Text(item.title).tag(item) }
                }
                .frame(maxWidth: 410)
                Spacer()
                Text("Run sample, Ask and tutor requests use your CLI.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            Divider()
            Review(state: samples, pull: pull).id(pull.id)
                .frame(height: 464)
        }
    }
}

struct SetupView: View {
    let showExamples: () -> Void
    @Environment(\.studio) private var studio
    @State private var report: SetupReport?
    @State private var copied = false
    @State private var check = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 58, height: 58)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Explore superagent").font(.title2.bold())
                    Text("Try three sample PRs offline in five views.").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Samples", action: showExamples)
                    .buttonStyle(PrimaryActionStyle(accent: studio.accent, foreground: studio.onAccent))
            }
            Divider()
            HStack {
                Text("Local tools").font(.headline)
                Spacer()
                Button("Check again", systemImage: "arrow.clockwise") {
                    copied = false
                    check += 1
                }.buttonStyle(.borderless)
            }
            Text("Connect GitHub to read your PRs. Choose Codex or Claude Code when you want a diagram or a second opinion. This check only looks for installed tools.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                tool("GitHub CLI", symbol: "arrow.triangle.pull", command: "gh auth login", found: report?.github)
                Divider()
                tool("Codex CLI", symbol: "terminal", command: "codex login", found: report?.codex)
                Divider()
                tool("Claude Code", symbol: "terminal", command: "claude auth login", found: report?.claude)
            }
            .studioPanel(cornerRadius: 14)
            HStack {
                Link("Setup guide", destination: ProjectLinks.guide)
                Spacer()
                Button(copied ? "Report copied" : "Copy diagnostics", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    guard let report else { return }
                    let board = NSPasteboard.general
                    board.clearContents()
                    copied = board.setString(report.text, forType: .string)
                }
                .disabled(report == nil).help(report?.text ?? "Checking installed tools")
            }
            Text("The report includes app and macOS versions, architecture and tool availability only.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(24)
        .task(id: check) {
            let result = await SetupReport.detect()
            if !Task.isCancelled { report = result }
        }
    }

    private func tool(_ name: String, symbol: String, command: String, found: Bool?) -> some View {
        HStack {
            Label(name, systemImage: symbol).fontWeight(.medium).frame(width: 145, alignment: .leading)
            Text(verbatim: command).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
            Spacer()
            if let found {
                Label(found ? "Found" : "Missing", systemImage: found ? "checkmark.circle.fill" : "minus.circle")
                    .foregroundStyle(found ? Color.green : .secondary)
            } else { ProgressView().controlSize(.small) }
        }.padding(.horizontal, 14).padding(.vertical, 12)
    }
}

private struct ShortcutsView: View {
    var body: some View {
        VStack(spacing: 10) {
            row("Toggle Agent Inbox", "⌘ I")
            row("Inbox commands", "⌘ K")
            row("Appearance and layout", "⌥ ⌘ ,")
            row("Manage GitHub", "⌘ ,")
            row("Refresh pull requests", "⌘ R")
            row("Filter the inbox", "⌘ F")
            row("Previous or next matching PR", "⌘ [    ⌘ ]")
            row("Show or hide the sidebar", "⌃ ⌘ S")
            row("Explore sample PRs", "⇧ ⌘ E")
            Divider()
            row("Browse patches", "⌘ D")
            row("Visualize or send a question", "⌘ Return")
            row("Open or resume a diagram thread", "⌥ ⌘ E")
            row("Socratic tutor in a review or the inbox", "⌥ ⌘ T    T")
            row("Visualize the current chat", "⌥ ⌘ G")
            row("Play or pause an illustrated review", "⌥ ⌘ P")
            row("Point & ask in Eagle’s Eye", "⌥ ⌘ K")
            row("Eagle’s Eye overview or detail", "⌘ 0    ⌘ 1")
            row("Previous or next step", "⌥ ←    ⌥ →")
        }.padding(24)
    }

    private func row(_ title: String, _ keys: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(keys).font(.system(.body, design: .monospaced)).foregroundStyle(.secondary)
        }
    }
}
