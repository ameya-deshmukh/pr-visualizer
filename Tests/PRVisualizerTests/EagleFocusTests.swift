import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct EagleFocusTests {
    private let story = Demo.eagleStory(for: Demo.pulls[0])
    private let map = Demo.eagleMap(for: Demo.pulls[0])

    private func focus(_ target: EagleTarget) -> EagleFocus {
        EagleFocus(target, story: story, map: map, trace: EagleTrace(story))
    }

    @Test func mapPreviewQuestionsOnlyIncludeThePatchChosenByTheReviewer() throws {
        let component = map.components[6]
        let selection = map.focus(component, with: "src/editor/receive.ts")
        #expect(selection.context.contains("Sync / Revision guard"))
        #expect(selection.context.contains("No scenario"))
        #expect(selection != map.focus(component, with: "src/drafts/draft.ts"))
        let evidence = try selection.evidence(question: "How are these related?", pull: Demo.pulls[0],
                                              files: Demo.files(for: Demo.pulls[0]))
        #expect(evidence.paths == ["src/editor/receive.ts"])
        #expect(throws: HarnessError.self) {
            try map.focus(component, with: "missing.ts").evidence(question: "Why?", pull: Demo.pulls[0],
                                                                  files: Demo.files(for: Demo.pulls[0]))
        }
    }

    @Test func componentQuestionsUseOnlyParticipatingFiles() throws {
        let guardNode = focus(.component(6))
        #expect(guardNode.before == "Not visited")
        #expect(guardNode.after == "Check for conflicts")
        #expect(guardNode.selection.context.contains("Symbol: dirty"))
        let evidence = try guardNode.selection.evidence(question: "Why?", pull: Demo.pulls[0],
                                                        files: Demo.files(for: Demo.pulls[0]))
        #expect(evidence.paths == ["src/editor/receive.ts"])
        #expect(Set(focus(.component(3)).selection.files) == ["src/editor/autosave.ts", "src/drafts/draft.ts"])
        #expect(focus(.component(1)).selection.context.contains("neither run visits it"))
    }

    @Test func selectionsKeepRunIdentityAndRespectRunBoundaries() throws {
        let trace = EagleTrace(story)
        let before = try #require(trace.points.first)
        let after = try #require(trace.points.first { $0.after })
        let old = focus(.operation(before))
        let new = focus(.operation(after))
        #expect(old.selection != new.selection)
        #expect(new.selection.context.contains("Previous: run boundary"))
        #expect(new.selection.context.contains("Next: Tab A.schedule save → notes"))
        #expect(new.selection.files == [story.parts[0].file])
        #expect(focus(.step(0)).selection != focus(.step(story.before.count)).selection)
        #expect(focus(.part(0)).selection != focus(.component(0)).selection)
    }

    @Test func reselectingAThreadRestoresItsTargetUntilReset() {
        let questions = DiagramQuestions()
        let part = focus(.part(5))
        questions.select(part)
        questions.select(nil)
        #expect(questions.eagleFocus == nil)
        questions.select(part.selection)
        #expect(questions.eagleFocus?.target == .part(5))
        questions.reset()
        questions.select(part.selection)
        #expect(questions.eagleFocus == nil)
    }

    @Test func suggestedQuestionsRespectTheTargetAndNeverReplaceEdits() throws {
        let questions = DiagramQuestions()
        let point = try #require(EagleTrace(story).points.first)
        for target in [EagleTarget.component(1), .part(0), .operation(point), .step(0)] {
            questions.select(focus(target))
            #expect(questions.question.isEmpty)
            questions.toggleDeepDive()
            #expect(questions.canAsk && !questions.asking && questions.turns.isEmpty)
            #expect(questions.question.contains("Neither run") == (target == .component(1)))
            #expect(questions.question.contains("operation") == (target == .operation(point)))
            questions.toggleDeepDive()
            #expect(questions.question.isEmpty)
            questions.question = "My own question"
            questions.toggleDeepDive()
            #expect(questions.question == "My own question")
        }
    }

    @Test func deepDiveUsesTheChosenHarnessOnlyOnAskAndResumesAtTheSameCard() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let stub = """
        input=$(cat)
        case "$input" in *'Revision guard'*) ;; *) exit 1 ;; esac
        case "$input" in *'one concrete input'*) ;; *) exit 2 ;; esac
        printf '%s' '{"is_error":false,"structured_output":{"answer":"Tab B keeps local edits.","files":["src/editor/receive.ts"]}}'
        """
        let state = Workspace(defaults: defaults, runner: HarnessClient(prefixArguments: ["-c", stub]) {
            $0 == .claude ? URL(fileURLWithPath: "/bin/sh") : nil
        })
        state.refresh()
        state.mode = .eagle
        state.harness = .claude
        let questions = state.questions
        questions.select(focus(.component(6)))
        questions.toggleDeepDive()
        let draft = questions.question
        #expect(!questions.asking && questions.recent == nil)
        questions.ask(in: state)
        while questions.asking { try await Task.sleep(for: .milliseconds(10)) }
        try #require(questions.error == nil)
        #expect(questions.turns.map(\.question) == [draft])
        questions.select(focus(.component(0)))
        #expect(questions.turns.isEmpty)
        questions.select(questions.recent)
        #expect(questions.eagleFocus?.target == .component(6))
        #expect(questions.turns.first?.response.files == ["src/editor/receive.ts"])
        questions.toggleDeepDive()
        #expect(questions.question.contains("edge case") && !questions.asking)
    }
}
