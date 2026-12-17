import Foundation
import Observation
import PRCore

/// Threads belong to the current diagram. Hiding the panel keeps completed turns in memory.
@MainActor @Observable
final class DiagramQuestions {
    private(set) var selection: DiagramSelection?
    private(set) var recent: DiagramSelection?
    struct Picture: Identifiable {
        let id = UUID()
        let exploration: ChatExploration
        var diagram: ChatDiagram { exploration.map.diagram }
        let replyCount: Int
        let imageCount: Int
    }
    private struct Thread {
        let id = UUID()
        var turns: [DiagramTurn] = []
        var attached: [ChatImage] = []
        var eagle: EagleFocus?
        var pictures: [Picture] = []
        var displayed: UUID?
        var picture: Picture? { pictures.first { $0.id == displayed } ?? pictures.last }
    }
    private var threads: [DiagramSelection: Thread] = [:]
    var threadID: UUID? { selection.flatMap { threads[$0]?.id } }
    var eagleFocus: EagleFocus? { selection.flatMap { threads[$0]?.eagle } }
    let attachments = ChatAttachments()
    private(set) var error: String?
    private var task: Task<Void, Never>?
    private var pictureTask: Task<Void, Never>?
    private(set) var pictureError: String?
    var drawing: Bool { pictureTask != nil }
    var picture: Picture? { selection.flatMap { threads[$0]?.picture } }
    var pictures: [Picture] { selection.flatMap { threads[$0]?.pictures } ?? [] }
    var chatRequest: ChatDiagramRequest? {
        guard let selection, !turns.isEmpty else { return nil }
        return ChatDiagramRequest(subject: selection.text, turns: turns)
    }
    static let limit = 500
    var question = "" {
        didSet { if oldValue != question { error = nil } }
    }
    var turns: [DiagramTurn] { selection.flatMap { threads[$0]?.turns } ?? [] }
    var asking: Bool { task != nil }
    private var trimmed: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }
    var prompt: String {
        if !trimmed.isEmpty { return trimmed }
        return attachments.images.isEmpty ? "Explain this selection." : "How do the attached images relate to this selection?"
    }
    var canAsk: Bool {
        let newImages = !attachments.images.isEmpty && attachments.images != turns.last?.images
        return selection != nil && !asking && !attachments.loading && attachments.error == nil && question.count <= Self.limit &&
            (turns.isEmpty || !trimmed.isEmpty || newImages)
    }

    func select(_ focus: EagleFocus) {
        threads[focus.selection, default: Thread()].eagle = focus
        select(focus.selection)
    }

    func select(_ target: DiagramSelection?) {
        guard target != selection else { return }
        cancel()
        cancelPicture()
        if let selection, let sent = turns.last?.images {
            // Never restore a removed image or carry an unsent draft into a resumed conversation.
            threads[selection]?.attached = attachments.images.filter(sent.contains)
        }
        selection = target
        attachments.reset(to: target.flatMap { threads[$0]?.attached } ?? [])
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
        let images = attachments.images
        task = Task { [runner = workspace.runner, files = workspace.files, harness = workspace.harness, prompt, turns] in
            defer { if !Task.isCancelled { task = nil } }
            do {
                let response = try await runner.explain(selection, question: prompt, history: turns, images: images,
                                                        pull: pull, files: files, harness: harness)
                try Task.checkCancellation()
                threads[selection, default: Thread()].turns.append(
                    DiagramTurn(question: prompt, response: response, images: images)
                )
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

    func visualizeChat(in workspace: Workspace, includeImages: Bool = false) {
        guard self === workspace.questions, !workspace.generating, !asking, !drawing, picture?.exploration.working != true,
              let selection, let request = chatRequest else { return }
        pictureError = nil
        let count = turns.count
        pictureTask = Task { [runner = workspace.runner, harness = workspace.harness] in
            defer { if !Task.isCancelled { pictureTask = nil } }
            do {
                let diagram = try await request.generate(using: runner, harness: harness, includeImages: includeImages)
                guard !Task.isCancelled, self.selection == selection else { return }
                let view = ChatExploration(diagram)
                if let previous = picture?.exploration {
                    view.style = previous.style
                    view.draft = previous.draft
                    if previous.depth == .overview { view.depth = .overview }
                }
                let next = Picture(exploration: view, replyCount: count,
                                   imageCount: includeImages ? request.images.count : 0)
                if let last = pictures.last, last.exploration.examples.isEmpty {
                    threads[selection]?.pictures.removeLast()
                }
                threads[selection]?.pictures.append(next)
                threads[selection]?.displayed = nil
                workspace.diagrams.didGenerate(in: workspace, chat: true)
            } catch {
                if !Task.isCancelled, self.selection == selection { pictureError = error.localizedDescription }
            }
        }
    }

    func display(_ target: Picture, example: ChatExploration.Exchange? = nil) {
        guard let selection, !drawing, picture?.exploration.working != true,
              pictures.contains(where: { $0.id == target.id }) else { return }
        if let example {
            guard target.exploration.examples.contains(where: { $0.id == example.id }) else { return }
            target.exploration.show(example)
        } else {
            target.exploration.depth = .details
        }
        threads[selection]?.displayed = target.id
        pictureError = nil
    }

    func cancelPicture() {
        picture?.exploration.cancel()
        pictureTask?.cancel()
        pictureTask = nil
        pictureError = nil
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
