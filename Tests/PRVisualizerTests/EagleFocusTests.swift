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
}
