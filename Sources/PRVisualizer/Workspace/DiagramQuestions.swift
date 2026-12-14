import Foundation
import Observation
import PRCore

/// Threads belong to the current diagram. Hiding the panel keeps completed turns in memory.
@MainActor @Observable
final class DiagramQuestions {
    private(set) var selection: DiagramSelection?
    private(set) var recent: DiagramSelection?
    private var threads: [DiagramSelection: [DiagramTurn]] = [:]
    private(set) var error: String?
    private var task: Task<Void, Never>?
    static let limit = 500
    var question = "" {
        didSet { if oldValue != question { error = nil } }
    }
    var turns: [DiagramTurn] { selection.flatMap { threads[$0] } ?? [] }
    var asking: Bool { task != nil }
    private var trimmed: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }
    var prompt: String { trimmed.isEmpty ? "Explain this selection." : trimmed }
    var canAsk: Bool {
        selection != nil && !asking && question.count <= Self.limit && (turns.isEmpty || !trimmed.isEmpty)
    }

    func select(_ target: DiagramSelection?) {
        guard target != selection else { return }
        cancel()
        selection = target
        if !turns.isEmpty { recent = target }
        question = ""
        error = nil
    }

    func reset() {
        select(nil)
        recent = nil
        threads.removeAll()
    }

    func ask(in workspace: Workspace) {
        guard canAsk, let selection, let pull = workspace.selected,
              !workspace.generating, !workspace.files.isEmpty else { return }
        error = nil
        task = Task { [runner = workspace.runner, files = workspace.files, harness = workspace.harness, prompt, turns] in
            defer { if !Task.isCancelled { task = nil } }
            do {
                let response = try await runner.explain(selection, question: prompt, history: turns,
                                                        pull: pull, files: files, harness: harness)
                try Task.checkCancellation()
                threads[selection, default: []].append(DiagramTurn(question: prompt, response: response))
                recent = selection
                question = ""
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

extension Sketchbook {
    func focus(_ text: String, area: String) -> DiagramSelection {
        DiagramSelection(text: text, context: """
        \(area) • \(question)
        Before: \(track(before))
        After: \(track(after))
        Example: \(example)
        """, files: files)
    }

    private func track(_ lane: Lane) -> String {
        let steps = [start, lane.action, lane.outcome].map { "\($0.caption) (\($0.label))" }
        return "\(steps.joined(separator: " → ")). \(lane.explanation)"
    }
}

extension Visualization {
    func focus(_ step: VisualStep, text: String? = nil) -> DiagramSelection {
        DiagramSelection(text: text ?? step.title, context: "\(step.title) • \(step.detail)\n\(summary)",
                         files: step.files)
    }
}
