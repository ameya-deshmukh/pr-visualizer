import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct DiagramRevisionTests {
    private func review() -> Workspace {
        let script = """
        input=$(cat)
        case "$*" in *"Show a save"*) exit 1;; esac
        case "$input" in *"PRIVATE"*|*'"editRequest":"invalid"'*) printf '{}'; exit;; esac
        case "$input" in *'"currentDiagram"'*"editor.dirty"*) ;; *) exit 1;; esac
        printf '%s' '{"summary":"A saves a title","steps":[{"title":"Protect B","detail":"B keeps its edit",
          "priority":"medium","files":["src/editor/receive.ts"],"dependsOn":[]}]}'
        """
        let runner = HarnessClient(timeout: .seconds(5), prefixArguments: ["-c", script]) { _ in URL(filePath: "/bin/sh") }
        let workspace = Workspace(runner: runner, examplesOnly: true)
        workspace.refresh()
        workspace.mode = .flow
        workspace.questions.select(DiagramSelection(text: "Save", context: "Edits", files: []))
        workspace.questions.question = "PRIVATE chat"
        workspace.tutor.show(selection: nil)
        workspace.tutor.draft = "PRIVATE answer"
        return workspace
    }

    @Test func changesOnlyTheDiagramAndUndoRestoresTheSampleWithoutGenerating() async throws {
        let state = review()
        let sample = try #require(state.visual)
        state.diagramRequest = "Show a save"
        #expect(!state.revising && !state.canUndoDiagramEdit)
        state.reviseDiagram()
        #expect(state.revising && state.visual == sample)
        while state.revising { try await Task.sleep(for: .milliseconds(10)) }
        let edited = try #require(state.generated)
        #expect(edited != sample && state.diagramRequest.isEmpty && state.canUndoDiagramEdit)
        for request in ["invalid", "Show a save"] {
            state.diagramRequest = request
            state.reviseDiagram()
            while state.revising { try await Task.sleep(for: .milliseconds(10)) }
            #expect(state.diagramRequest == request && state.visual == edited && state.generationError != nil)
        }
        state.undoDiagramEdit()
        #expect(state.visual == sample && state.generated == nil && !state.revising && !state.canUndoDiagramEdit)
        #expect(state.questions.question == "PRIVATE chat" && state.tutor.draft == "PRIVATE answer")
    }

    @Test func cancellationKeepsTheRequestAndChangingReviewInvalidatesIt() async throws {
        let state = review()
        let original = state.visual
        state.diagramRequest = "Show a save"
        state.reviseDiagram()
        state.cancelGeneration()
        #expect(!state.revising && state.visual == original && state.diagramRequest == "Show a save")
        #expect(state.questions.question == "PRIVATE chat" && state.tutor.draft == "PRIVATE answer")
        for change in [{ state.harness = .claude }, { state.mode = .impact }, { state.moveSelection(by: 1) }] {
            state.diagramRequest = "Show a save"
            state.reviseDiagram()
            #expect(state.revising)
            change()
            await Task.yield()
            #expect(!state.revising && state.diagramRequest.isEmpty && state.generated == nil)
        }
    }
}
