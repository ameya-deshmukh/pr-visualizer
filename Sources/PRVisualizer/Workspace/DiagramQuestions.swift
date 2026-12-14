import Foundation
import Observation
import PRCore

/// Selection and answers belong to the visible diagram, independent of its generation.
@MainActor @Observable
final class DiagramQuestions {
    private(set) var selection: DiagramSelection?
    private(set) var answer: Explanation?
    private(set) var error: String?
    private var task: Task<Void, Never>?
    static let limit = 500
    var question = "" {
        didSet { if oldValue != question { answer = nil; error = nil } }
    }
    var asking: Bool { task != nil }

    func select(_ target: DiagramSelection?) {
        guard target != selection else { return }
        cancel()
        selection = target
        question = ""
        answer = nil
        error = nil
    }

    func ask(in workspace: Workspace) {
        guard let selection, let pull = workspace.selected, !workspace.generating, !asking,
              !workspace.files.isEmpty, question.count <= Self.limit else { return }
        answer = nil
        error = nil
        task = Task { [runner = workspace.runner, files = workspace.files, harness = workspace.harness, question] in
            defer { if !Task.isCancelled { task = nil } }
            do {
                let response = try await runner.explain(selection, question: question, pull: pull,
                                                        files: files, harness: harness)
                try Task.checkCancellation()
                answer = response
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
