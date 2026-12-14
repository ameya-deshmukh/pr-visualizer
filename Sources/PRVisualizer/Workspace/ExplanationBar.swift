import PRCore
import SwiftUI

struct ExplainButton: View {
    let target: DiagramSelection
    var overview = false
    @Environment(DiagramQuestions.self) private var questions

    var body: some View {
        let open = questions.selection != nil
        let resume = questions.recent.flatMap { overview || target.context == $0.context ? $0 : nil }
        let title = open ? "Done" : (resume == nil ? "Explain" : "Resume")
        Button {
            questions.select(open ? nil : (resume ?? target))
        } label: {
            Label(title, systemImage: open || resume == nil ? "highlighter" : "bubble.left.and.bubble.right")
                .padding(.vertical, 2)
        }
        .fixedSize()
        .keyboardShortcut("e", modifiers: [.command, .option])
        .help(open ? "Hide thread (Esc)" : resume.map { "Resume thread about \($0.text) (⌥⌘E)" }
              ?? "Ask about this diagram, highlight text or select an item (⌥⌘E)")
        .contextMenu {
            if let resume, resume != target, !open {
                Button(overview ? "Ask about the whole diagram…" : "Ask about the whole step…") {
                    questions.select(target)
                }
            }
        }
    }
}

struct ExplanationBar: View {
    let workspace: Workspace
    let selection: DiagramSelection
    let availableHeight: CGFloat
    let openFile: (String) -> Void
    @Environment(DiagramQuestions.self) private var questions
    @Environment(\.colorScheme) private var scheme
    @State private var expanded = false
    @State private var showingInfo = false
    @FocusState private var composing: Bool

    private var accent: Color { workspace.mode.accent(in: scheme) }
    private var started: Bool { questions.asking || !questions.turns.isEmpty }
    private var disclosure: String {
        "Sends your selection, question, recent replies, diagram context, PR title, description and cited patches to \(workspace.harness.name)."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider()
            header.padding(.horizontal, 20).padding(.vertical, 9)
            if started {
                ThreadTranscript(harness: workspace.harness, accent: accent, openFile: openFile)
            }
            if let error = questions.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary).padding(.horizontal, 20)
            } else if questions.question.count > DiagramQuestions.limit {
                Text("Limit your question to \(DiagramQuestions.limit) characters.")
                    .foregroundStyle(.secondary).padding(.horizontal, 20)
            }
            composer.padding(.horizontal, 20).padding(.top, started ? 8 : 0).padding(.bottom, 11)
            if !started {
                Text(disclosure).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 20).padding(.bottom, 10)
            }
        }
        .frame(height: started ? (expanded ? availableHeight : min(335, max(216, availableHeight * 0.47))) : nil)
        .background(.bar)
        .onChange(of: questions.asking) {
            if !questions.asking { composing = true }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Label(selection.text, systemImage: "highlighter")
                .labelStyle(.titleAndIcon).font(.headline).foregroundStyle(accent)
                .lineLimit(1).truncationMode(.middle).help(selection.text)
            Spacer(minLength: 0)
            if started {
                if questions.turns.count > 1 {
                    Text("\(questions.turns.count) replies").font(.callout).fixedSize()
                }
                Button("What gets sent", systemImage: "info.circle") { showingInfo.toggle() }
                    .help("What gets sent")
                    .popover(isPresented: $showingInfo) { Text(disclosure).frame(width: 290).padding() }
                Button(expanded ? "Show diagram" : "Expand thread",
                       systemImage: expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
                    expanded.toggle()
                }
                .help(expanded ? "Show diagram" : "Expand thread")
            }
            Button("Hide thread", systemImage: "xmark") { questions.select(nil) }
                .keyboardShortcut(.cancelAction).help("Hide thread (Esc)")
        }
        .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
    }

    private var composer: some View {
        @Bindable var questions = questions
        let initial = questions.turns.isEmpty
        return HStack(spacing: 10) {
            if questions.asking {
                ProgressView().controlSize(.small)
                Text("\(workspace.harness.name) is replying…").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { questions.cancel() }
            } else {
                TextField(initial ? "Ask a question or leave blank to explain" : "Ask a follow-up…",
                          text: $questions.question, axis: .vertical)
                    .lineLimit(1...3).textFieldStyle(.roundedBorder)
                    .focused($composing)
                    .onSubmit { questions.ask(in: workspace) }
                Button {
                    questions.ask(in: workspace)
                } label: {
                    Label("Ask \(workspace.harness.name)", systemImage: "paperplane.fill")
                }
                .fixedSize().buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!questions.canAsk)
            }
        }
        .controlSize(.large)
    }
}
