import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct SessionReviewTests {
    let items = TriageQueueTests()
    let base = String(repeating: "b", count: 40)

    func setup() -> AgentSession {
        let suite = UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        prefs.set(GitHubSource.cli.rawValue, forKey: "connection")
        prefs.set("me", forKey: "login")
        prefs.set(["org/app"], forKey: "repositories")
        let api = GitHubClient { _ in throw GitHubFailure("Sign-in expired") }
        let reviews = ReviewService(github: api, directory: .temporaryDirectory.appending(path: UUID().uuidString)) { _, _ in
            Issue.record("A failed preflight must never send a review")
            return Data()
        }
        let session = AgentSession(workspace: Workspace(defaults: prefs), reviews: reviews)
        let pulls = [items.pull(1), items.pull(2)]
        session.accept(InboxSnapshot(pulls: pulls, facts: [pulls[0].id: InboxFacts(baseSHA: base)]))
        return session
    }

    @Test func refusalRestoresTheNoteAndLeavesTheNextCardSelected() async throws {
        let session = setup()
        let item = try #require(session.current)
        let preview = ReviewDraft(pull: item.pull, baseSHA: base, account: "me", verdict: .comment, note: "Keep this")
        session.confirm(preview)
        #expect(session.queue.marks[item.revision] == .sending)
        #expect(session.current?.pull.number == 2)
        session.confirm(preview)
        #expect(session.submissions.count == 1)
        await session.submissions[item.revision]?.value
        #expect(session.current?.pull.number == 2)
        #expect(session.queue.attention.first?.id == item.id)
        session.queue.show(item)
        #expect(session.draft(.comment)?.note == "Keep this")
        #expect(session.draft(.approve)?.note == "")
    }

    @Test func stalePreviewsAndSamplesCannotSend() throws {
        let session = setup()
        let preview = try #require(session.draft(.approve))
        #expect(preview.event == "COMMENT")
        session.accept(InboxSnapshot(pulls: [preview.pull], facts: [preview.pull.id: InboxFacts(baseSHA: base)],
                                     staleRepositories: ["org/app"]))
        #expect(!session.isCurrent(preview))
        session.preview = preview
        session.stop()
        #expect(session.preview == nil)
        session.confirm(preview)
        #expect(session.submissions.isEmpty && session.current?.id == preview.pull.id)
        #expect(AgentSession(workspace: Workspace(examplesOnly: true)).draft(.approve) == nil)
    }

    @Test func previousDecisionsApplyOnlyToTheirRevision() throws {
        let session = setup()
        let preview = try #require(session.draft(.changes))
        var record = ReviewTransaction(preview).record
        session.restore([record])
        #expect(session.draft(.comment) == nil)
        record.reviewID = 71
        session.restore([record])
        #expect(session.queue.marks[record.revision] == .sent(.changes))
        session.accept(InboxSnapshot(pulls: [items.pull(1, sha: "c")]))
        #expect(session.queue.returned.contains(record.pullID))
        #expect(session.queue.visible.count == 1)
        #expect(record.link?.fragment == "pullrequestreview-71")
    }
}
