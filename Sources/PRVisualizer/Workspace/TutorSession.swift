import Foundation
import Observation
import PRCore

/// Each topic stays pinned while the reviewer points elsewhere or changes the visualization.
@Observable @MainActor
final class TutorSession {
    private struct Page {
        var lesson = SocraticLesson()
        var draft = ""
    }

    private var pages: [DiagramSelection?: Page] = [:]
    private var task: Task<Void, Never>?
    private(set) var presented = false
    private(set) var focus: DiagramSelection?
    private(set) var error: String?
    private(set) var pendingAnswer: String?
    var busy: Bool { task != nil }
    var lesson: SocraticLesson { pages[focus]?.lesson ?? SocraticLesson() }
    var draft: String {
        get { pages[focus]?.draft ?? "" }
        set { pages[focus, default: Page()].draft = newValue }
    }
    var topics: [DiagramSelection] { pages.keys.compactMap { $0 }.sorted { $0.text < $1.text } }

    func show(selection: DiagramSelection?) {
        if pages.isEmpty { focus = selection }
        presented = true
    }

    func choose(_ topic: DiagramSelection?) {
        guard focus != topic else { return }
        cancel()
        focus = topic
    }

    func hide() {
        cancel()
        presented = false
    }

    func reset(keepOpen: Bool = false) {
        cancel()
        if !keepOpen { presented = false }
        pages.removeAll()
        focus = nil
    }

    func restart() {
        cancel()
        pages[focus] = nil
    }

    func cancel() {
        task?.cancel()
        task = nil
        pendingAnswer = nil
        error = nil
    }

    func send(_ action: SocraticLesson.Action, in workspace: Workspace) {
        guard self === workspace.tutor, presented, !busy, let pull = workspace.selected,
              lesson.stage != nil, lesson.turns.isEmpty == (action == .start),
              !SocraticLesson.evidence(workspace.files, focus: focus).isEmpty else { return }
        if case .answer(let text) = action {
            guard text == draft, SocraticLesson.validAnswer(text) else { return }
            pendingAnswer = text
        }
        error = nil
        task = Task { [lesson, focus, harness = workspace.harness, files = workspace.files] in
            defer {
                if !Task.isCancelled {
                    pendingAnswer = nil
                    task = nil
                }
            }
            do {
                let updated = try await lesson.responding(to: action, focus: focus, pull: pull, files: files,
                                                          harness: harness, using: workspace.runner)
                guard !Task.isCancelled, pull.sameContent(as: workspace.selected), workspace.harness == harness,
                      presented, self.focus == focus else { return }
                pages[focus, default: Page()].lesson = updated
                if case .answer(let answer) = action, draft == answer { draft = "" }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    func discuss(in workspace: Workspace) {
        guard self === workspace.tutor, presented, !busy, workspace.questions.selection == nil,
              let turn = lesson.turns.last, !turn.question.isEmpty else { return }
        workspace.questions.select(DiagramSelection(text: turn.question, context: focus?.context ?? "PR review",
                                                    files: turn.files))
    }
}
