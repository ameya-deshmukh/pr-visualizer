import PRCore
import SwiftUI

struct ChatExampleBar: View {
    let workspace: Workspace
    @Bindable var view: ChatExploration
    @Environment(\.studio) private var studio
    @FocusState private var editing: Bool
    @State private var history = false
    @State private var info = false
    var reader = ReaderSize(name: "example history", width: 390, height: 340)

    private var chat: DiagramQuestions { workspace.questions }
    private var disclosure: String {
        "Ask \(workspace.harness.name) sends your question, the diagram, the chosen path and the chat text and file citations behind the picture. Follow-ups include the active example. Screenshots and extra patches stay out of this request. Examples are hypothetical. The app does not run them against a service."
    }

    var body: some View {
        let limit = DiagramQuestions.limit
        let count = chat.pictures.reduce(0) { $0 + $1.exploration.examples.count }
        if let error = view.error {
            HStack {
                Label(error, systemImage: "exclamationmark.triangle").lineLimit(2)
                Spacer()
                IconButton(title: "Dismiss error", systemImage: "xmark") { view.cancel() }
            }.padding(.horizontal, 14).padding(.vertical, 5).background(.orange.opacity(0.1))
        }
        HStack(spacing: 8) {
            if count > 0 {
                Button("\(count)", systemImage: "clock.arrow.circlepath") { history = true }
                    .buttonStyle(.borderless).monospacedDigit().padding(.leading, 8)
                    .fixedSize().help("Revisit examples").accessibilityLabel("Example history, \(count) examples")
                    .disabled(view.working || chat.drawing)
                    .popover(isPresented: $history) { examples }
            }
            IconButton(title: "What gets sent", systemImage: "info.circle") { info = true }
                .foregroundStyle(.secondary)
                .help(disclosure).popover(isPresented: $info) { Text(disclosure).frame(width: 310).padding() }
            TextField(view.active == nil ? "Try an example, like a Stripe checkout…" : "Ask about this example…",
                      text: $view.draft)
                .textFieldStyle(.plain).font(.system(size: 14)).focused($editing)
                .accessibilityLabel("Ask for a hypothetical example")
                .onSubmit { view.ask(in: workspace) }
                .disabled(view.working)
            if view.draft.count > limit {
                Text("\(view.draft.count)/\(limit)").font(.caption.monospacedDigit()).foregroundStyle(.red)
            }
            if view.working {
                ProgressView().controlSize(.small)
                Button("Cancel") { view.cancel() }
            } else {
                let enabled = view.canSend && !chat.drawing
                Button { view.ask(in: workspace) } label: {
                    Label("Ask \(workspace.harness.name)", systemImage: "arrow.up")
                        .font(.callout.weight(.semibold)).fixedSize()
                        .padding(.horizontal, 13).frame(height: studio.compact ? 28 : 32)
                        .foregroundStyle(enabled ? studio.onAccent : studio.accent)
                        .background(studio.accent.opacity(enabled ? 1 : 0.11), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain).disabled(!enabled).help(disclosure)
            }
        }
        .padding(.leading, 5).padding(studio.compact ? 4 : 6)
        .studioPanel(cornerRadius: 22)
        .overlay {
            if editing {
                Capsule().strokeBorder(studio.accent, lineWidth: 1.5).allowsHitTesting(false)
            }
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Example history").font(.headline)
                Spacer()
                if let latest = chat.pictures.last {
                    Button("Latest diagram") {
                        history = false
                        chat.display(latest)
                    }
                }
                reader.controls
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(chat.pictures.reversed()) { picture in
                        ForEach(picture.exploration.examples.reversed()) { entry in
                            Button {
                                history = false
                                chat.display(picture, example: entry)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(verbatim: entry.prompt).font(.headline)
                                    Text(verbatim: entry.example.answer).foregroundStyle(.secondary)
                                    Text("\(entry.example.steps.count) steps · \(picture.replyCount) \(picture.replyCount == 1 ? "reply" : "replies")")
                                        .font(.caption.weight(.medium)).foregroundStyle(.tint)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                                .background(view.active?.id == entry.id ? studio.accent.opacity(0.12) : .clear,
                                            in: .rect(cornerRadius: 10))
                                .studioPanel(cornerRadius: 10)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.scrollBounceBehavior(.basedOnSize)
        }
        .padding(16).readerFrame(reader)
        .background(studio.canvas)
    }
}
