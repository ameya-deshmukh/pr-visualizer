import PRCore
import SwiftUI

struct ExplainButton: View {
    let target: DiagramSelection
    @Environment(DiagramQuestions.self) private var questions

    var body: some View {
        Button {
            questions.select(questions.selection == nil ? target : nil)
        } label: {
            Label(questions.selection == nil ? "Explain" : "Done", systemImage: "highlighter")
                .padding(.vertical, 2)
        }
        .fixedSize()
        .keyboardShortcut("e", modifiers: [.command, .option])
        .help(questions.selection == nil ? "Ask about this diagram, highlight text or select an item (⌥⌘E)" : "Close explanation (Esc)")
    }
}

struct ExplanationBar: View {
    let workspace: Workspace
    let selection: DiagramSelection
    let openFile: (String) -> Void
    @Environment(DiagramQuestions.self) private var questions
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        @Bindable var questions = questions
        let accent = workspace.mode.accent(in: scheme)
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Label(selection.text, systemImage: "highlighter")
                    .lineLimit(2).truncationMode(.middle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(accent).help(selection.text)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(accent.opacity(0.12), in: .rect(cornerRadius: 7))
                    .frame(maxWidth: 194, alignment: .leading)
                TextField("Ask a question or leave blank to explain", text: $questions.question)
                    .textFieldStyle(.roundedBorder).controlSize(.large)
                    .onSubmit { questions.ask(in: workspace) }
                    .disabled(questions.asking)
                if questions.asking {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { questions.cancel() }
                } else {
                    Button {
                        questions.ask(in: workspace)
                    } label: {
                        Label("Ask \(workspace.harness.name)", systemImage: "paperplane.fill")
                            .padding(.vertical, 3)
                    }
                    .buttonStyle(.borderedProminent).fixedSize()
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(questions.question.count > DiagramQuestions.limit)
                }
                Button("Close explanation", systemImage: "xmark") { questions.select(nil) }
                    .labelStyle(.iconOnly).buttonStyle(.plain).padding(4)
                    .keyboardShortcut(.cancelAction).help("Close explanation (Esc)")
            }
            if let answer = questions.answer {
                ViewThatFits(in: .vertical) {
                    result(answer).fixedSize(horizontal: false, vertical: true)
                    ScrollView { result(answer) }
                }
                .frame(maxHeight: 125, alignment: .top)
                .fixedSize(horizontal: false, vertical: true)
            } else if let error = questions.error {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
            } else if questions.question.count > DiagramQuestions.limit {
                Text("Limit your question to \(DiagramQuestions.limit) characters.").foregroundStyle(.secondary)
            } else {
                Text("Sends your selection, question, diagram context, PR title, description and cited patches to \(workspace.harness.name).")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(.bar)
    }

    private func result(_ answer: Explanation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: answer.answer).font(.system(size: 14)).lineSpacing(3)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            if !answer.files.isEmpty { FileLinks(paths: answer.files, openFile: openFile) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
