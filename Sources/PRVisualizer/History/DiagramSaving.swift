import PRCore
import SwiftUI

extension Workspace {
    var diagramScope: DiagramScope? {
        guard historyAvailable, let pull = selected, repositories.contains(pull.repository) else { return nil }
        return DiagramScope(account: account, repository: pull.repository, number: pull.number)
    }

    var historyAvailable: Bool {
        !isSample && !account.isEmpty && !repositories.isEmpty && !changedAccount
    }
}

@MainActor
struct DiagramCapture {
    let scope: DiagramScope
    let revision: String
    let style: VisualMode
    let thread: UUID?
    let kind: DiagramSnapshot.Kind
    let render: () -> CGImage?

    init?(_ workspace: Workspace, chat: Bool) {
        guard let scope = workspace.diagramScope, let pull = workspace.selected else { return nil }
        self.scope = scope
        revision = pull.headSHA
        if chat {
            let questions = workspace.questions
            guard let view = questions.picture?.exploration, let thread = questions.threadID else { return nil }
            self.thread = thread
            style = view.style
            kind = view.active != nil ? .example : view.depth == .overview ? .overview : .details
            let route = view.route
            let layout = ChatLayout(route, style: style, overview: kind == .overview, turns: questions.turns)
            render = { ChatDrawing(route: route, layout: layout).render(.light) }
        } else {
            guard let visual = workspace.generated else { return nil }
            thread = nil
            kind = .review
            style = workspace.mode
            render = { [style] in ReviewDrawing(visual: visual, mode: style).render() }
        }
    }

    func save(to archive: DiagramArchive) async throws -> String {
        guard let image = render() else { throw DiagramArchive.Failure.image }
        return try await archive.save(image, in: scope, revision: revision, style: style, thread: thread, kind: kind)
    }
}

@MainActor @Observable
final class DiagramSaving {
    let defaults: UserDefaults
    let archive: DiagramArchive
    var failures: [DiagramScope: String] = [:]
    private(set) var updated = UUID()

    init(_ defaults: UserDefaults, archive: DiagramArchive) {
        self.defaults = defaults
        self.archive = archive
    }

    func didGenerate(in workspace: Workspace, chat: Bool = false) {
        guard let scope = workspace.diagramScope, defaults.bool(forKey: scope.preference),
              let capture = DiagramCapture(workspace, chat: chat) else { return }
        Task {
            do {
                _ = try await capture.save(to: archive)
                failures[scope] = nil
                updated = UUID()
            } catch {
                failures[scope] = error.localizedDescription
            }
        }
    }
}
