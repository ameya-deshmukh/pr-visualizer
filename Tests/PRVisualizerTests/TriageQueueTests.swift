import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

struct TriageQueueTests {
    @Test func pollingDoesNotReopenASnoozedOrReviewedCardInAnEmptyQueue() throws {
        var queue = TriageQueue()
        let snapshot = InboxSnapshot(pulls: [pull(1)])
        queue.replace(snapshot)
        let wake = Date(timeIntervalSince1970: 100)
        queue.advance(snooze: wake)
        queue.replace(snapshot)
        #expect(queue.split == .review && queue.selected == nil)
        queue.expireSnoozes(at: wake)
        #expect(queue.selected?.id == pull(1).id)
        queue.advance(.sent(.approve))
        queue.replace(snapshot)
        #expect(queue.split == .review && queue.selected == nil)
        queue.choose(.all)
        #expect(queue.selected?.id == pull(1).id)
    }

    @Test func updatedHeadReturnsForReviewEvenWithPreviousChangesRequested() {
        let item = pull(1, sha: "b")
        var queue = TriageQueue()
        queue.returned.insert(item.id)
        queue.replace(InboxSnapshot(pulls: [item], facts: [
            item.id: InboxFacts(baseSHA: "a", decision: "CHANGES_REQUESTED")
        ]))
        #expect(queue.visible.first?.id == item.id && queue.split == .review)
    }

    func pull(_ n: Int, sha: String = "a", base: String = "main") -> PullRequest {
        PullRequest(repository: "org/app", number: n, title: "Change \(n)", author: "me", base: base,
                    head: "task-\(n)", headSHA: String(repeating: sha, count: 40),
                    updatedAt: Date(timeIntervalSince1970: Double(n)), isDraft: false)
    }

    @Test func frozenSessionKeepsFocusAndLeavesIncomingRowsBehindIndicator() throws {
        var queue = TriageQueue()
        let two = pull(2), one = pull(1)
        queue.replace(InboxSnapshot(pulls: [two, one]))
        #expect(queue.selected?.id == one.id)
        queue.move(1)
        queue.replace(InboxSnapshot(pulls: [pull(3), two, one]))
        #expect(queue.arrivals == [pull(3).id])
        #expect(queue.visible.map(\.id) == [one.id, two.id])
        #expect(queue.selected?.id == two.id)
        queue.revealArrivals()
        #expect(queue.selected?.pull.number == 3 && queue.arrivals.isEmpty)
    }

    @Test func snoozeAndPendingReviewArePerRevision() throws {
        var queue = TriageQueue()
        let one = pull(1), two = pull(2)
        queue.replace(InboxSnapshot(pulls: [one, two]))
        queue.advance(snooze: Date.distantFuture)
        #expect(queue.rows(in: .snoozed).first?.pull == one)
        queue.advance(.sending)
        #expect(queue.visible.isEmpty && queue.selected == nil)
        queue.replace(InboxSnapshot(pulls: [pull(1, sha: "b"), two]))
        #expect(queue.visible.map(\.id) == [one.id])
        #expect(queue.attention.isEmpty)
        queue.marks[queue.items[1].revision] = .uncertain
        #expect(queue.attention.first?.id == two.id && queue.selected?.id == one.id)
    }

    @Test func filtersDependenciesAndEvidence() throws {
        var queue = TriageQueue()
        let two = pull(2, base: "task-1")
        queue.replace(InboxSnapshot(pulls: [pull(1), two]))
        #expect(queue.rows(in: .waiting).first?.parent == 1)
        queue.query = "TASK-2"
        #expect(queue.rows(in: .all).map(\.pull) == [two])
        let file = ChangedFile(path: "Auth.swift", status: "added", additions: 2, deletions: 0, patch: nil)
        let risk = ReviewRisk(InboxFacts(baseSHA: "a", fileCount: 1), files: [file])
        #expect(risk.level == .elevated && risk.incomplete)
    }

    @Test func sequentialNavigationWithFiveHundredRows() throws {
        var queue = TriageQueue()
        queue.replace(InboxSnapshot(pulls: (1...500).map { pull($0) }))
        let clock = ContinuousClock()
        let times = (0..<100).map { _ in clock.measure { queue.move(1) } }.sorted()
        #expect(queue.selected?.pull.number == 101)
        #expect(times[94] < .milliseconds(100))
        print("500-row queue, selection p95", times[94])
    }

    @Test func clearFiltersAndSwitchQueuesWithoutRetainingAnInvisibleSelection() throws {
        var queue = TriageQueue()
        let parent = pull(1), child = pull(2, base: "task-1")
        queue.replace(InboxSnapshot(pulls: [parent, child]))
        queue.choose(.waiting)
        let row = try #require(queue.selected)
        #expect(row.id == child.id && queue.status(row) == "Depends on #1")
        queue.query = "no match"
        queue.risk = .elevated
        queue.selectFirst()
        #expect(queue.filtered && queue.selected == nil)
        queue.resetFilters()
        #expect(!queue.filtered && queue.selected?.id == child.id)
        queue.choose(.review)
        #expect(queue.selected?.id == parent.id)
        queue.marks[row.revision] = .uncertain
        #expect(queue.status(row) == "Unconfirmed")
    }
}
