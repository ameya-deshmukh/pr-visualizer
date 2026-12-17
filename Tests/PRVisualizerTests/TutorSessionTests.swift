import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct TutorSessionTests {
    private func workspace() -> Workspace {
        let script = """
        input=$(cat)
        case "$input" in *'SECRET DRAFT'*) exit 12;; esac
        case "$input" in
          *'"learnerAnswer":"broken"'*) printf '{}'; exit;;
          *'"learnerAnswer":"invalid finish"'*) feedback=Finished; question=''; advance=true;;
          *'"learnerAnswer":"guess"'*) feedback=Reconsider; question='Is it dirty?'; advance=false;;
          *'"learnerAnswer":"guard"'*) feedback=Protected; question='What if the timestamps match?'; advance=true;;
          *'"learnerAnswer":"tie"'*) feedback=Complete; question=''; advance=true;;
          *'"learnerAnswer":"Friday"'*) feedback=Correct; question='Which guard?'; advance=true;;
          *'Give a small clue'*) feedback=Clue; question='What is dirty?'; advance=false;;
          *'Explain the current answer'*) feedback=Explanation; question='What if the tab was clean?'; advance=false;;
          *) feedback=''; question='What stays in the other tab?'; advance=false;;
        esac
        printf '{"advance":%s,"feedback":"%s","question":"%s","files":["src/editor/receive.ts"]}' "$advance" "$feedback" "$question"
        """
        let runner = HarnessClient(timeout: .seconds(5), prefixArguments: ["-c", script]) { _ in URL(filePath: "/bin/sh") }
        let state = Workspace(runner: runner, examplesOnly: true)
        state.refresh()
        return state
    }

    private func wait(_ tutor: TutorSession) async throws {
        while tutor.busy { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func onlySuccessfulIndependentAnswersAdvanceTheLesson() async throws {
        let state = workspace()
        let tutor = state.tutor
        tutor.show(selection: nil)
        #expect(!tutor.busy && tutor.lesson.turns.isEmpty)
        tutor.send(.start, in: state)
        tutor.send(.start, in: state)
        try await wait(tutor)
        #expect(tutor.lesson.turns.count == 1)
        tutor.draft = "SECRET DRAFT"
        for action in [SocraticLesson.Action.hint, .explain] {
            tutor.send(action, in: state)
            #expect(tutor.pendingAnswer == nil)
            try await wait(tutor)
            #expect(tutor.error == nil && tutor.draft == "SECRET DRAFT")
        }
        #expect(tutor.lesson.turns.map(\.feedback) == ["", "Clue", "Explanation"])
        for text in ["broken", "invalid finish"] {
            tutor.draft = text
            tutor.send(.answer(text), in: state)
            #expect(tutor.pendingAnswer == text)
            try await wait(tutor)
            #expect(tutor.pendingAnswer == nil)
            #expect(tutor.error != nil && tutor.lesson.turns.count == 3 && tutor.draft == text)
        }
        for (text, goal) in [("guess", SocraticLesson.Stage.predict), ("Friday", .trace), ("guard", .challenge), ("tie", nil)] {
            tutor.draft = text
            tutor.send(.answer(text), in: state)
            #expect(tutor.pendingAnswer == text)
            try await wait(tutor)
            #expect(tutor.pendingAnswer == nil)
            #expect(tutor.error == nil && tutor.lesson.stage == goal && tutor.draft.isEmpty)
        }
        tutor.send(.hint, in: state)
        #expect(!tutor.busy && tutor.lesson.turns.count == 7)
        tutor.restart()
        #expect(tutor.lesson.stage == .predict && tutor.lesson.turns.isEmpty)
    }

    @Test func cancelledAnswersReturnToTheDraftWithoutAddingATurn() async throws {
        let state = workspace()
        let tutor = state.tutor
        tutor.show(selection: nil)
        tutor.send(.start, in: state)
        try await wait(tutor)
        tutor.draft = "Friday"
        tutor.send(.answer(tutor.draft), in: state)
        #expect(tutor.pendingAnswer == "Friday" && tutor.busy)
        tutor.cancel()
        #expect(tutor.pendingAnswer == nil && tutor.draft == "Friday" && !tutor.busy)
        #expect(tutor.lesson.turns.count == 1)
    }

    @Test func chatAndTopicDraftsStaySeparateAcrossLayoutAndStyleChanges() async throws {
        let state = workspace()
        let tutor = state.tutor
        let focus = Demo.sketchbook(for: Demo.pulls[0]).focus("Tuesday", area: "After")
        state.questions.select(focus)
        state.questions.question = "SECRET DRAFT"
        tutor.show(selection: focus)
        tutor.send(.start, in: state)
        try await wait(tutor)
        #expect(tutor.focus == focus && tutor.lesson.turns.count == 1)
        tutor.draft = "One thought"
        tutor.discuss(in: state)
        #expect(state.questions.selection == focus && state.questions.question == "SECRET DRAFT")
        tutor.choose(nil)
        #expect(tutor.draft.isEmpty && tutor.lesson.turns.isEmpty && tutor.topics == [focus])
        tutor.draft = "Another thought"
        tutor.choose(focus)
        tutor.hide()
        state.mode = .eagle
        tutor.show(selection: nil)
        #expect(tutor.draft == "One thought" && tutor.lesson.turns.count == 1)
        tutor.discuss(in: state)
        #expect(state.questions.selection?.text == "What stays in the other tab?")
        #expect(state.questions.selection?.files == ["src/editor/receive.ts"])
        #expect(!state.questions.asking && state.questions.question.isEmpty)
        tutor.choose(nil)
        #expect(tutor.draft == "Another thought")
        state.harness = .claude
        #expect(tutor.topics.isEmpty && tutor.draft.isEmpty && tutor.lesson.turns.isEmpty)
    }

    @Test func navigationAndClosingCancelObsoleteWork() async throws {
        let state = workspace()
        let tutor = state.tutor
        let selection = Demo.sketchbook(for: Demo.pulls[0]).focus("Tuesday", area: "After")
        for change in [{ tutor.hide() }, { tutor.choose(selection) }, { state.moveSelection(by: 1) }, { state.stop() }] {
            tutor.show(selection: nil)
            tutor.send(.start, in: state)
            #expect(tutor.busy)
            change()
            #expect(!tutor.busy && tutor.error == nil && tutor.lesson.turns.isEmpty)
        }
        await Task.yield()
        #expect(!tutor.presented && tutor.topics.isEmpty && tutor.lesson.turns.isEmpty)
    }
}
