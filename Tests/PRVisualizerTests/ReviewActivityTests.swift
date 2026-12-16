import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct ReviewActivityTests {
    @Test func activitySeparatesRejectedUnconfirmedAndConfirmedOutsideTheOpenQueue() {
        let session = AgentSession(workspace: Workspace(examplesOnly: true))
        session.accept(InboxSnapshot(pulls: []))
        func draft(_ number: Int, agent: String) -> ReviewDraft {
            ReviewDraft(pull: TriageQueueTests().pull(number), baseSHA: String(repeating: "b", count: 40),
                        account: "me", verdict: .changes, note: "Private draft", reason: .style, agent: agent)
        }
        let rejected = draft(12, agent: "Maple")
        let key = rejected.pull.id + "@" + rejected.pull.headSHA
        session.failed[key] = rejected
        session.queue.marks[key] = .rejected("Check permissions.")
        let pending = ReviewTransaction(draft(13, agent: "Ash")).record
        var posted = ReviewTransaction(draft(14, agent: "Beech")).record
        posted.reviewID = 98
        posted.deliveryIssue = true
        session.restore([posted, pending])

        let sheet = ReviewActivity(session: session)
        #expect(session.current == nil)
        #expect(sheet.entries(matching: "").map(\.status) == ["Unconfirmed", "Rejected", "Confirmed"])
        #expect(sheet.entries(matching: "MAPLE").first?.failure == "Check permissions.")
        #expect(sheet.entries(matching: "private draft").isEmpty)
        #expect(sheet.entries(matching: "#13").first?.link?.absoluteString == "https://github.com/org/app/pull/13")
        #expect(sheet.entries(matching: "confirmed").map(\.record?.id) == [posted.id])
        #expect(sheet.entries(matching: "beech").first?.record?.deliveryIssue == true)
        #expect(sheet.entries(matching: " #14 ").first?.link?.fragment == "pullrequestreview-98")
        session.queue.marks[key] = .sending
        #expect(sheet.entries(matching: "rejected").isEmpty)
        #expect(NSHostingView(rootView: sheet).fittingSize == CGSize(width: 600, height: 500))
    }

    @Test func aReceiptArrivingWhileTheConfirmationIsOpenPreventsClearing() async throws {
        let session = SessionReviewTests().setup()
        let draft = try #require(session.draft(.approve))
        let pending = ReviewTransaction(draft).record
        session.restore([pending])
        let sheet = ReviewActivity(session: session)
        let toClear = try #require(sheet.entries(matching: "unconfirmed").first?.record)
        var posted = pending
        posted.reviewID = 33
        session.restore([posted])
        await session.clearAfterCheckingGitHub(toClear)
        #expect(sheet.entries(matching: "unconfirmed").isEmpty)
        #expect(sheet.entries(matching: "confirmed").first?.link?.fragment == "pullrequestreview-33")
        #expect(session.notice == nil)
    }
}
