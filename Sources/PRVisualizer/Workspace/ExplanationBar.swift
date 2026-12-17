import PRCore
import SwiftUI
import UniformTypeIdentifiers

struct ExplainButton: View {
    let target: DiagramSelection
    var overview = false
    @Environment(DiagramQuestions.self) private var questions
    @Environment(\.studio) private var studio
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let accent = studio.hue.color(dark: scheme == .dark)
        let open = questions.selection != nil
        let resume = questions.recent.flatMap { overview || target.context == $0.context ? $0 : nil }
        let title = open ? "Done" : (resume == nil ? "Explain" : "Resume")
        Button {
            questions.select(open ? nil : (resume ?? target))
        } label: {
            Label(title, systemImage: open ? "checkmark" : (resume == nil ? "highlighter" : "bubble.left.and.bubble.right"))
                .font(.callout.weight(.semibold)).foregroundStyle(accent)
                .padding(.horizontal, 11).frame(height: 28)
                .background(accent.opacity(0.1), in: .rect(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).fixedSize()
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
    var answeringTutor = false
    @Environment(DiagramQuestions.self) private var questions
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studio) private var studio
    private var expanded: Bool { workspace.expandedPane == .chat }
    @State private var showingInfo = false
    @State private var dropping = false
    @FocusState private var editingChat: Bool
    @State private var headerHeight: CGFloat = 0
    @State private var footerHeight: CGFloat = 0
    @State private var exchangeHeight: CGFloat = 0
    var panes = PanePreferences()

    private var accent: Color { studio.accent }
    private var gap: CGFloat { expanded ? 0 : (studio.compact ? 8 : 12) }
    private var inset: CGFloat { studio.compact ? 12 : 16 }
    private var started: Bool { questions.asking || !questions.turns.isEmpty }
    private var supportsImages: Bool { workspace.harness == .codex && !questions.asking }
    private var attachments: ChatAttachments { questions.attachments }
    private var showImages: Bool { supportsImages && !attachments.images.isEmpty }
    private var panel: PaneSize {
        let normal = workspace.tutor.presented && questions.turns.count <= 1
            ? min(260, max(208, availableHeight * 0.4))
            : min(335, max(216, availableHeight * 0.47))
        let controls = headerHeight + footerHeight
        let fit = min(335, controls + exchangeHeight + studio.rowInset * 2 + 2)
        return .chat(panes.chat, height: availableHeight - gap, controls: controls,
                     transcript: started ? max(fit, normal + (showImages ? 58 : 0)) : 0)
    }
    private var disclosure: String {
        let input = workspace.harness == .codex ? "question, attached images" : "question"
        return "Sends your selection, \(input), recent conversation, diagram context, PR title, description and cited patches to \(workspace.harness.name)."
    }

    var body: some View {
        let automaticDraft = !started && !expanded && panes.chat == 0
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.leading, inset).padding(.trailing, inset - 6).padding(.vertical, studio.compact ? 4 : 7)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            if started {
                Divider()
                ThreadTranscript(harness: workspace.harness, accent: accent, openFile: openFile,
                                 exchangeHeight: $exchangeHeight)
                Divider()
            } else {
                Spacer(minLength: 0)
            }
            footer.fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
        }
        .fixedSize(horizontal: false, vertical: automaticDraft)
        .frame(height: automaticDraft ? nil : expanded ? availableHeight : panel.value)
        .studioPanel(cornerRadius: 16)
        .overlay {
            if dropping { RoundedRectangle(cornerRadius: 16).strokeBorder(accent, lineWidth: 2).allowsHitTesting(false) }
        }
        .padding(.top, gap)
        .overlay(alignment: .top) {
            if !expanded {
                PaneDivider(name: "chat", edge: .bottom, size: panel, preferred: panes.$chat)
                    .frame(height: gap)
            }
        }
        .onDrop(of: supportsImages ? [UTType.image, .fileURL] : [], isTargeted: $dropping) { items in
            guard supportsImages else { return false }
            attachments.add(providers: items)
            return true
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !started, let focus = questions.eagleFocus {
                comparison(focus).padding(.horizontal, inset).padding(.bottom, 8)
            }
            if let error = attachments.error ?? questions.error {
                HStack {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(StudioAccent.orange.color(dark: studio.dark))
                    if attachments.error != nil {
                        Button("Dismiss") { attachments.dismissError() }.buttonStyle(.borderless)
                    }
                }
                .padding(.horizontal, inset).padding(.vertical, 6)
            } else if questions.question.count > DiagramQuestions.limit {
                Text("Limit your question to \(DiagramQuestions.limit) characters.")
                    .foregroundStyle(.secondary).padding(.horizontal, inset)
            }
            if showImages {
                HStack(spacing: 14) {
                    ChatImages(images: attachments.images, remove: attachments.remove)
                    Text("Included with follow-ups until removed.").font(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, inset).padding(.top, 9).padding(.bottom, 5)
            }
            composer.padding(.horizontal, inset).padding(.top, started ? 10 : 0).padding(.bottom, 10)
            if !started {
                Text(disclosure).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, inset).padding(.bottom, 12)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 2) {
            HStack(spacing: 8) {
                Image(systemName: "highlighter").foregroundStyle(accent).accessibilityHidden(true)
                Text(verbatim: selection.text).font(.headline).foregroundStyle(Color.primary)
                    .lineLimit(expanded ? 5 : studio.compact ? 1 : 2).help(selection.text)
            }
            Spacer(minLength: 8)
            if workspace.mode == .eagle, !questions.asking,
               questions.question.isEmpty || questions.question == questions.deepDive {
                let clear = !questions.question.isEmpty
                Button(action: questions.toggleDeepDive) {
                    Label(clear ? "Clear suggestion" : "Go deeper", systemImage: clear ? "arrow.uturn.backward" : "sparkles")
                        .font(.callout.weight(.semibold)).foregroundStyle(accent)
                        .padding(.horizontal, 6).frame(height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).fixedSize().padding(.trailing, 5)
                .help(clear ? "Remove the suggested question" : "Draft a question you can edit before sending")
            }
            if started {
                if !questions.turns.isEmpty {
                    VisualizeChatButton(workspace: workspace, accent: accent)
                        .padding(.trailing, 6)
                }
                if questions.turns.count > 1 {
                    Label("\(questions.turns.count)", systemImage: "bubble.left")
                        .font(.callout).monospacedDigit().fixedSize().padding(.horizontal, 4)
                        .accessibilityLabel("\(questions.turns.count) replies").help("\(questions.turns.count) replies")
                }
                IconButton(title: "What gets sent", systemImage: "info.circle") { showingInfo.toggle() }
                    .help("What gets sent")
                    .popover(isPresented: $showingInfo) {
                        Text(disclosure + "\n\n" + workspace.chatDisclosure).frame(width: 290).padding()
                    }
            }
            ReviewExpandButton(workspace: workspace, pane: .chat)
            IconButton(title: "Hide thread", systemImage: "xmark") { questions.select(nil) }
                .keyboardShortcut(workspace.expandedPane == nil ? .cancelAction : nil)
                .help(expanded ? "Hide thread" : "Hide thread (Esc)")
        }
        .foregroundStyle(.secondary)
    }

    @ViewBuilder private func comparison(_ focus: EagleFocus) -> some View {
        if focus.isIdle {
            Label("Neither run visits this component. Scenario files provide background only.", systemImage: "info.circle")
                .font(.callout).foregroundStyle(.secondary)
        } else {
            HStack(spacing: 9) {
                summary("Before", focus.before, scheme == .dark ? .orange : SketchInk.before.accent)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                summary("After", focus.after, accent)
            }
            .font(.callout)
        }
    }

    private func summary(_ run: String, _ value: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Text(run).fontWeight(.semibold).foregroundStyle(color).fixedSize()
            Text(verbatim: value).lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 9).frame(height: 23)
        .background(color.opacity(0.09), in: .rect(cornerRadius: 6))
        .help("\(run) · \(value)").accessibilityElement(children: .combine)
    }

    private var composer: some View {
        let initial = questions.turns.isEmpty
        return HStack(spacing: 10) {
            if questions.asking {
                TypingDots().accessibilityHidden(true)
                Text("\(workspace.harness.name) is replying…").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { questions.cancel() }
            } else {
                if supportsImages {
                    if attachments.loading { ProgressView().controlSize(.small) }
                    else {
                        AttachImagesButton(attachments: attachments)
                            .buttonStyle(.borderless).foregroundStyle(accent)
                    }
                }
                QuestionField(workspace: workspace, placeholder: initial
                              ? "Ask a question or leave blank to explain" : "Ask a follow-up…")
                    .focused($editingChat)
                Button {
                    questions.ask(in: workspace)
                } label: {
                    if questions.error == nil {
                        Label("Ask \(workspace.harness.name)", systemImage: "arrow.up")
                    } else {
                        Label("Try again", systemImage: "arrow.clockwise")
                    }
                }
                .fixedSize().buttonStyle(ChatSendStyle()).help(disclosure)
                .keyboardShortcut(answeringTutor ? nil : KeyboardShortcut(.return, modifiers: .command))
                .disabled(!questions.canAsk)
            }
        }
        .controlSize(.large)
        .modifier(ChatComposer(focused: editingChat))
    }
}
