import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct DiagramQuestionsTests {
    private let target = Demo.sketchbook(for: Demo.pulls[0]).focus("Tuesday", area: "After")

    @Test func selectionIsLocalAndAnswersKeepTheOriginalDiagram() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let binary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: binary) }
        try Data("""
        #!/bin/sh
        cat >/dev/null
        printf '%s' '{"is_error":false,"structured_output":{"answer":"Tab B receives the saved draft.","files":["src/editor/receive.ts"]}}'
        """.utf8).write(to: binary)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
        let runner = HarnessClient(timeout: .seconds(10)) { $0 == .claude ? binary : nil }
        let state = Workspace(defaults: defaults, runner: runner)
        state.refresh()
        state.harness = .claude
        let original = state.visual
        let questions = state.questions
        questions.select(target)
        #expect(!questions.asking && questions.answer == nil)
        questions.question = "Which tab gets the update?"
        questions.ask(in: state)
        while questions.asking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(questions.error == nil)
        #expect(questions.answer?.files == ["src/editor/receive.ts"])
        #expect(state.visual == original && state.generated == nil)
        questions.select(nil)
        #expect(questions.answer == nil && questions.question.isEmpty)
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
