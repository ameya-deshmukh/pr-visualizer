import Foundation
import Observation
import PRCore

enum ChatDepth: String, CaseIterable {
    case overview = "Overview", details = "Details", example = "Example"
}

@MainActor @Observable
final class ChatExploration {
    struct Exchange: Identifiable {
        let id = UUID()
        let prompt: String
        let example: ChatExample
        let ending: Int?
        let previous: UUID?
    }

    let map: ChatMap
    var style = VisualMode.flow
    var depth = ChatDepth.details
    var ending: Int?
    var draft = ""
    private(set) var examples: [Exchange] = []
    private(set) var selected: Exchange?
    private(set) var error: String?
    private var task: Task<Void, Never>?

    init(_ diagram: ChatDiagram) { map = ChatMap(diagram) }

    var active: Exchange? { depth == .example ? selected : nil }
    var branch: Int? {
        if let active { return active.ending }
        return ending ?? (style == .walkthrough ? map.endings.first : nil)
    }
    var route: ChatRoute { map.route(ending: branch, example: active?.example) }
    var working: Bool { task != nil }
    private var prompt: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    var canSend: Bool { !working && !prompt.isEmpty && draft.count <= DiagramQuestions.limit }

    func show(_ entry: Exchange) {
        selected = entry
        ending = entry.ending
        depth = .example
        error = nil
    }

    func ask(in workspace: Workspace) {
        let chat = workspace.questions
        guard canSend, !chat.drawing, let picture = chat.picture, picture.exploration === self else { return }
        let prior = active
        let ending = branch
        if let saved = examples.last(where: {
            $0.ending == ending && $0.prompt == prompt && ($0.previous == prior?.id || $0.id == prior?.id)
        }) {
            show(saved)
            draft = ""
            return
        }
        let request = ChatExampleRequest(diagram: map.diagram, turns: Array(chat.turns.prefix(picture.replyCount)),
            prompt: prompt, path: map.indices(ending: ending).map { $0 + 1 }, previous: prior?.example)
        error = nil
        task = Task { [runner = workspace.runner, harness = workspace.harness, prompt, ending] in
            defer { if !Task.isCancelled { task = nil } }
            do {
                let result = try await request.generate(using: runner, harness: harness)
                guard !Task.isCancelled, chat.picture?.exploration === self else { return }
                let exchange = Exchange(prompt: prompt, example: result, ending: ending, previous: prior?.id)
                examples.append(exchange)
                show(exchange)
                workspace.diagrams.didGenerate(in: workspace, chat: true)
                draft = ""
            } catch {
                if !Task.isCancelled, chat.picture?.exploration === self { self.error = error.localizedDescription }
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
        error = nil
    }
}
