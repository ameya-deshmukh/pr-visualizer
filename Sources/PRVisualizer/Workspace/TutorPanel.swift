import PRCore
import SwiftUI

private extension SocraticLesson.Stage {
    var title: String {
        switch self {
        case .predict: "Predict"
        case .trace: "Trace"
        case .challenge: "Edge case"
        }
    }
}

struct TutorPanel: View {
    let workspace: Workspace
    let openFile: (String) -> Void
    @FocusState.Binding var answering: Bool
    @Environment(\.studio) private var studio
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var info = false

    private var tutor: TutorSession { workspace.tutor }
    private var lesson: SocraticLesson { tutor.lesson }
    private var selection: DiagramSelection? { workspace.questions.selection }
    private var provider: String { workspace.harness.name }
    private var disclosure: String {
        let scope = tutor.focus == nil ? "available patch excerpts" : "the selected diagram context and its cited patches"
        return "Your \(provider) CLI receives the PR title, description, \(scope), recent lesson turns and answers you send. Chat and images stay separate."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if lesson.turns.isEmpty {
                introduction
            } else {
                progress
                transcript
            }
            if let error = tutor.error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(StudioAccent.orange.color(dark: studio.dark))
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14).padding(.vertical, 8)
            }
            Divider()
            controls.padding(studio.compact ? 10 : 14)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .studioPanel(cornerRadius: 16)
        .tint(studio.accent)
    }

    private var header: some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                Label("Socratic tutor", systemImage: "graduationcap.fill")
                    .font(.headline).foregroundStyle(studio.accent)
                IconButton(title: "How Socratic tutoring works", systemImage: "info.circle") { info.toggle() }
                    .help("How Socratic tutoring works and what gets sent")
                    .popover(isPresented: $info) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Socratic tutor").font(.headline)
                            Text("In this Jane Street–style exercise, you predict an outcome, defend it from the diff and test a new assumption. A partial answer leads to a smaller question.")
                            Text("Hint offers a clue. Explain gives the answer and tries a different example. Only your own answers move the lesson forward.")
                            Text(disclosure).foregroundStyle(.secondary)
                            Text("Check the tutor against the patch. Lessons stay in memory until you change PRs, switch providers or quit.")
                                .foregroundStyle(.secondary)
                        }.frame(width: 288).fixedSize(horizontal: false, vertical: true).padding(18)
                    }
                Spacer()
                ReviewExpandButton(workspace: workspace, pane: .tutor)
                IconButton(title: "Hide tutor", systemImage: "xmark", action: tutor.hide)
                    .keyboardShortcut(workspace.expandedPane == nil && selection == nil && !workspace.generating
                                      ? .cancelAction : nil)
                    .help("Hide tutor and keep this lesson")
            }
            HStack(spacing: 8) {
                Menu {
                    Button("Whole PR") { tutor.choose(nil) }
                    if let selection, !tutor.topics.contains(selection) {
                        Button(selection.text) { tutor.choose(selection) }
                    }
                    ForEach(tutor.topics, id: \.self) { topic in
                        Button(topic.text) { tutor.choose(topic) }
                    }
                } label: {
                    Text(verbatim: tutor.focus?.text ?? "Whole PR").lineLimit(1)
                }
                .menuStyle(.borderlessButton).font(.callout.weight(.medium))
                .help(tutor.focus?.text ?? "Choose a lesson topic")
                Spacer(minLength: 0)
                if let selection, selection != tutor.focus {
                    Button("Use selection") { tutor.choose(selection) }
                        .help("Study \(selection.text) in a separate lesson")
                        .fixedSize().buttonStyle(.borderless)
                }
            }.font(.callout)
        }
        .padding(.leading, 14).padding(.trailing, 9).padding(.vertical, 9)
    }

    private var introduction: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Think it through").font(.title2.bold())
                goal("1", "Predict the result", "What changes for one concrete input?")
                goal("2", "Trace the path", "Which parts of the system make it happen?")
                goal("3", "Test the edge case", "What if one assumption changes?")
                Text(disclosure).font(.callout).foregroundStyle(.secondary).lineSpacing(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        }
    }

    private func goal(_ number: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(.callout.weight(.bold)).foregroundStyle(studio.accent)
                .frame(width: 25, height: 25).background(studio.accent.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.semibold)
                Text(detail).foregroundStyle(.secondary).lineSpacing(1)
            }
        }
    }

    private var progress: some View {
        HStack(spacing: 5) {
            let stages = SocraticLesson.Stage.allCases
            let current = lesson.stage.flatMap(stages.firstIndex) ?? stages.count
            ForEach(stages.indices, id: \.self) { index in
                VStack(spacing: 6) {
                    Capsule().fill(index <= current ? studio.accent : Color.secondary.opacity(0.2)).frame(height: 3)
                    HStack(spacing: 3) {
                        if index < current { Image(systemName: "checkmark") }
                        Text(stages[index].title)
                    }.font(.caption.weight(.semibold)).foregroundStyle(index == current ? studio.accent : .secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(index < current ? "Complete" : index == current ? "Current" : "Upcoming")
            }
        }.padding(.horizontal, 14).padding(.top, 12)
    }

    private var transcript: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(lesson.turns.indices, id: \.self) { index in
                        let turn = lesson.turns[index]
                        if case .answer(let answer) = turn.action {
                            SentMessage(text: answer).padding(.leading, 28)
                                .accessibilityLabel("Your answer, \(answer)").transition(.identity)
                        }
                        VStack(alignment: .leading, spacing: 9) {
                            if turn.question.isEmpty {
                                Label("Lesson complete", systemImage: "checkmark.circle.fill")
                                    .font(.headline).foregroundStyle(studio.accent)
                            } else if turn.action == .hint || turn.action == .explain {
                                Label(turn.action == .hint ? "Hint" : "Explanation",
                                      systemImage: turn.action == .hint ? "lightbulb" : "text.book.closed")
                                    .font(.callout.weight(.semibold)).foregroundStyle(studio.accent)
                            }
                            if !turn.feedback.isEmpty { Text(verbatim: turn.feedback).lineSpacing(2) }
                            if !turn.question.isEmpty {
                                Text(verbatim: turn.question).font(.system(size: 15, weight: .semibold)).lineSpacing(3)
                            }
                            FileLinks(paths: turn.files, openFile: openFile).foregroundStyle(studio.accent)
                        }
                        .modifier(ChatBubble(outgoing: false))
                        .frame(maxWidth: 720, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading).id(index)
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .topLeading)))
                    }
                    if let answer = tutor.pendingAnswer {
                        SentMessage(text: answer, pending: true).padding(.leading, 28)
                            .accessibilityLabel("Your answer, \(answer)").id("pending").transition(.identity)
                    }
                }
                .textSelection(.enabled).padding(15)
                .animation(reduced ? nil : .snappy(duration: 0.23), value: lesson.turns.count)
            }
            .onChange(of: lesson.turns.count, initial: true) {
                scroll.scrollTo(lesson.turns.count - 1, anchor: .top)
            }
            .onChange(of: tutor.pendingAnswer) {
                if tutor.pendingAnswer != nil { scroll.scrollTo("pending", anchor: .bottom) }
            }
        }.id(tutor.focus)
    }

    @ViewBuilder private var controls: some View {
        if tutor.busy {
            HStack {
                TypingDots().accessibilityHidden(true)
                Text("Waiting for \(provider)…").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel", action: tutor.cancel)
            }
        } else if lesson.turns.isEmpty {
            if workspace.loadingFiles {
                ProgressView("Loading patches…").controlSize(.small)
            } else if SocraticLesson.evidence(workspace.files, focus: tutor.focus).isEmpty {
                Text("No patch excerpts for this topic. A lesson needs code evidence.").foregroundStyle(.secondary)
            } else {
                Button { tutor.send(.start, in: workspace) } label: {
                    Label("Start with \(provider)", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryActionStyle(accent: studio.accent, foreground: studio.onAccent))
                .help(disclosure)
            }
        } else if lesson.stage == nil {
            Button("Start over", systemImage: "arrow.counterclockwise", action: tutor.restart)
        } else {
            composer
        }
    }

    private var composer: some View {
        @Bindable var tutor = tutor
        let valid = SocraticLesson.validAnswer(tutor.draft)
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button("Hint", systemImage: "lightbulb") { tutor.send(.hint, in: workspace) }
                    .help("Ask for a smaller question without sending the draft")
                Button("Explain", systemImage: "text.book.closed") { tutor.send(.explain, in: workspace) }
                    .help("Explain the answer and try a variation without sending the draft")
                Spacer(minLength: 0)
                if selection == nil {
                    Button("Chat", systemImage: "bubble.left") { tutor.discuss(in: workspace) }
                        .help("Open this question in chat without sending it")
                }
            }.font(.callout.weight(.medium)).buttonStyle(.borderless).fixedSize(horizontal: false, vertical: true)
            if !valid && !tutor.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Shorten your answer to \(SocraticLesson.answerLimit) characters or fewer.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                TextField("Your reasoning…", text: $tutor.draft, axis: .vertical)
                    .lineLimit(1...(workspace.expandedPane == .tutor ? 8 : 3))
                    .textFieldStyle(.plain).controlSize(.large)
                    .focused($answering).id(tutor.focus)
                Button { tutor.send(.answer(tutor.draft), in: workspace) } label: {
                    Image(systemName: "arrow.up").fontWeight(.bold)
                }
                .buttonStyle(ChatSendStyle())
                .disabled(!valid).accessibilityLabel("Send answer").help("Send answer (⌘Return)")
                .keyboardShortcut(answering ? KeyboardShortcut(.return, modifiers: .command) : nil)
            }
            .modifier(ChatComposer(focused: answering))
        }
    }
}
