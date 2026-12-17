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
        let runner = HarnessClient(timeout: .seconds(10), prefixArguments: [binary.path]) {
            $0 == .claude ? URL(fileURLWithPath: "/bin/sh") : nil
        }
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
        #expect(questions.transcript.map(\.question) == questions.turns.map(\.question))
        questions.question = "Cancel me"
        questions.ask(in: state)
        #expect(questions.transcript.count == 3)
        questions.cancel()
        #expect(questions.transcript.count == 2)
        #expect(questions.turns.count == 2 && questions.question == "Cancel me")
        questions.select(nil)
        #expect(questions.recent == target && questions.turns.isEmpty && questions.question.isEmpty)
        questions.select(Demo.sketchbook(for: Demo.pulls[0]).focus("Tuesday", area: "Before"))
        #expect(questions.turns.isEmpty && questions.canAsk)
        questions.select(target)
        #expect(questions.turns.count == 2 && questions.error == nil)
        #expect(questions.transcript.allSatisfy { $0.reply != nil })
        state.mode = .flow
        #expect(questions.selection == nil && questions.recent == nil)
        questions.select(target)
        #expect(questions.turns.isEmpty)
    }

    @Test func pictureIsScopedToTheChatAndNeverReplacesTheReviewOrDraft() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stub = """
        input=$(cat)
        case "$input" in
          *"Draw one explanatory diagram"*)
            case "$input" in *"UNSENT"*|*"unrelated"*|*"patch marker"*) exit 1 ;; esac
            case "$input" in *"break refresh"*) printf '{}'; exit ;; esac
            case "$input" in *"second question"*) replies=2 ;; *) replies=1 ;; esac
            printf '%s' '{"title":"Tabs","takeaway":"Local edits survive.","nodes":[
            {"kind":"subject","parent":0,"drawing":"broadcast","label":"Tue","relation":"Start","title":"Save","detail":"Send Tuesday.","replies":[1]},
            {"kind":"outcome","parent":1,"drawing":"document","label":"Draft","relation":"Dirty","title":"Keep edits","detail":"Skip apply.","replies":['"$replies"']}]}';;
          *) printf '%s' '{"answer":"The edit stays local.","files":[]}' ;;
        esac
        """
        let state = Workspace(defaults: defaults, runner: HarnessClient(timeout: .seconds(4), prefixArguments: ["-c", stub]) {
            $0 == .codex ? URL(fileURLWithPath: "/bin/sh") : nil
        })
        state.refresh()
        let original = state.visual
        let chat = state.questions
        func wait() async throws {
            while chat.asking || chat.drawing { try await Task.sleep(for: .milliseconds(10)) }
        }
        chat.select(DiagramSelection(text: "Tabs", context: "unrelated", files: target.files))
        chat.visualizeChat(in: state)
        #expect(!chat.drawing)
        chat.ask(in: state)
        chat.visualizeChat(in: state)
        #expect(!chat.drawing)
        try await wait()
        chat.question = "UNSENT"
        chat.visualizeChat(in: state)
        try await wait()
        #expect(chat.picture?.replyCount == 1 && chat.question == "UNSENT")
        #expect(chat.turns.count == 1 && original == state.visual && state.generated == nil)
        chat.question = "second question"
        chat.ask(in: state)
        try await wait()
        #expect(chat.turns.count == 2 && chat.picture?.replyCount == 1)
        chat.visualizeChat(in: state)
        try await wait()
        #expect(chat.picture?.replyCount == 2)
        chat.question = "break refresh"
        chat.ask(in: state)
        try await wait()
        chat.visualizeChat(in: state)
        try await wait()
        #expect(chat.picture?.replyCount == 2 && chat.pictureError != nil && chat.error == nil)
        chat.visualizeChat(in: state)
        chat.select(target)
        #expect(!chat.drawing && chat.picture == nil && chat.pictureError == nil)
        chat.select(chat.recent)
        #expect(chat.picture?.replyCount == 2)
        state.harness = .claude
        #expect(chat.picture == nil && chat.recent == nil)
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
