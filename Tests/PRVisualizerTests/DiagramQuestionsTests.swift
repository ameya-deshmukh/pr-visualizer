import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct DiagramQuestionsTests {
    private let target = Demo.sketchbook(for: Demo.pulls[0]).focus("Tuesday", area: "After")

    @Test func followUpsKeepTheDiagramAndResumeOnlyTheirOwnThread() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let binary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: binary) }
        try Data("""
        #!/bin/sh
        input=$(cat)
        case "$input" in
            *'"question":"What if it has edits?"'*)
                case "$input" in *'"priorQuestion":"Which tab gets the update?"'*) ;; *) exit 2 ;; esac
                case "$input" in *'"priorAnswer":"Tab B receives'*) ;; *) exit 3 ;; esac
                printf '%s' '{"is_error":false,"structured_output":{"answer":"Tab B keeps its local edits.","files":[]}}' ;;
            *"Fail please"*) exit 1 ;;
            *) printf '%s' '{"is_error":false,"structured_output":{"answer":"Tab B receives the saved draft.","files":["src/editor/receive.ts"]}}' ;;
        esac
        """.utf8).write(to: binary)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
        let runner = HarnessClient(timeout: .seconds(10)) { $0 == .claude ? binary : nil }
        let state = Workspace(defaults: defaults, runner: runner)
        state.refresh()
        state.harness = .claude
        let original = state.visual
        let questions = state.questions
        questions.select(target)
        #expect(!questions.asking && questions.turns.isEmpty && questions.canAsk)
        questions.question = "Which tab gets the update?"
        questions.ask(in: state)
        while questions.asking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(questions.error == nil)
        #expect(questions.turns.first?.response.files == ["src/editor/receive.ts"])
        #expect(questions.question.isEmpty && !questions.canAsk)
        questions.question = "   "
        questions.ask(in: state)
        #expect(!questions.asking)
        questions.question = "What if it has edits?"
        #expect(questions.turns.count == 1)
        questions.ask(in: state)
        while questions.asking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(questions.turns.map(\.question) == ["Which tab gets the update?", "What if it has edits?"])
        #expect(questions.turns.last?.response.answer == "Tab B keeps its local edits.")
        #expect(state.visual == original && state.generated == nil)
        questions.question = "Fail please"
        questions.ask(in: state)
        while questions.asking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(questions.turns.count == 2 && questions.error != nil && questions.question == "Fail please")
        questions.question = "Cancel me"
        questions.ask(in: state)
        questions.cancel()
        #expect(questions.turns.count == 2 && questions.question == "Cancel me")
        questions.select(nil)
        #expect(questions.recent == target && questions.turns.isEmpty && questions.question.isEmpty)
        questions.select(Demo.sketchbook(for: Demo.pulls[0]).focus("Tuesday", area: "Before"))
        #expect(questions.turns.isEmpty && questions.canAsk)
        questions.select(target)
        #expect(questions.turns.count == 2 && questions.error == nil)
        state.mode = .flow
        #expect(questions.selection == nil && questions.recent == nil)
        questions.select(target)
        #expect(questions.turns.isEmpty)
    }

    @Test func navigationCancelsPendingAnswers() async {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = Workspace(defaults: defaults, runner: HarnessClient { _ in nil })
        state.refresh()
        let questions = state.questions
        for action in [{ state.harness = .claude }, { state.mode = .flow },
                       { state.moveSelection(by: 1) }, { state.stop() }] {
            questions.select(target)
            questions.ask(in: state)
            #expect(questions.asking)
            action()
            await Task.yield()
            #expect(!questions.asking && questions.error == nil && questions.selection == nil)
        }
    }
}
