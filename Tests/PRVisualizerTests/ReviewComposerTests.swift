import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct ReviewComposerTests {
    private func draft(_ verdict: ReviewVerdict, own: Bool = false, note: String = "",
                       reason: ReviewReason? = nil) -> ReviewDraft {
        let pull = PullRequest(repository: "team/app", number: 201, title: String(repeating: "Long title ", count: 12),
                               author: own ? "me" : "other", base: "main", head: String(repeating: "topic/", count: 12),
                               headSHA: String(repeating: "a", count: 40), updatedAt: .now, isDraft: false)
        return ReviewDraft(pull: pull, baseSHA: String(repeating: "b", count: 40), account: "me",
                           verdict: verdict, note: note, reason: reason, agent: "agent-name")
    }

    @Test func oneConfirmationSendsExactlyTheEditedPreview() throws {
        let original = draft(.changes, own: true, note: "Check this.", reason: .scope)
        var editor = ReviewEditor(original)
        #expect(editor.preview.body == original.body)
        #expect(editor.action == "Post comment")
        editor.reason = .missingTest
        editor.note = " Please test the fallback. "
        #expect(editor.confirm(stillCurrent: false) == nil)
        let preview = editor.preview
        let attempt = editor.confirm(stillCurrent: true)
        let confirmed = try #require(attempt)
        #expect(confirmed.body == preview.body && confirmed.body == "Needs changes · Missing test\n\nPlease test the fallback.")
        #expect(confirmed.event == "COMMENT" && confirmed.pull == original.pull && confirmed.baseSHA == original.baseSHA)
        #expect(confirmed.agent == original.agent)
        #expect(editor.confirm(stillCurrent: true) == nil)
    }

    @Test func changesNeedBothAReasonAndNote() {
        var editor = ReviewEditor(draft(.changes))
        #expect(editor.needsReason)
        #expect(editor.action == "Request changes")
        #expect(editor.confirm(stillCurrent: true) == nil)
        editor.reason = .bug
        #expect(!editor.needsReason)
        #expect(editor.confirm(stillCurrent: true) == nil)
        editor.note = "Fix the date."
        #expect(editor.confirm(stillCurrent: true)?.event == "REQUEST_CHANGES")
        #expect(ReviewEditor(draft(.approve)).action == "Approve PR")
        #expect(ReviewEditor(draft(.comment)).issue(stillCurrent: true) != nil)
    }

    @Test func sheetFitsMinimumWindowWithLongLabelsAndAnOutdatedReview() {
        for verdict in ReviewVerdict.allCases {
            let input = draft(verdict, own: true, note: String(repeating: "feedback\n", count: 30))
            let view = ReviewComposer(draft: input, stillCurrent: false, cancel: {}) { _ in Issue.record("Unexpected submission") }
            for theme in [StudioTheme(), StudioTheme(hue: .violet, material: .solid, dark: true, compact: true)] {
                let size = NSHostingView(rootView: view.environment(\.studio, theme)).fittingSize
                #expect(size.width == 552 && size.height < 560)
            }
        }
    }
}
