import Foundation
import Testing
@testable import PRCore

struct ReviewJournalTests {
    @Test func journalSurvivesRestartAndProtectsPendingRevisionsWithoutStoringNotes() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let review = ReviewTransaction(ReviewFixture().draft(.comment, note: "Unpublished note"))
        try ReviewJournal(directory: root).begin(review)
        let reopened = try ReviewJournal(directory: root)
        let previous = try #require(reopened.entries(account: "OWNER", repositories: ["team/app"]).first)
        #expect(previous.record.reviewID == nil && previous.record.id == review.record.id)
        #expect(try reopened.entries(account: "other", repositories: ["team/app"]).isEmpty)
        #expect(try reopened.entries(account: "owner", repositories: ["other/repo"]).isEmpty)
        let duplicate = ReviewTransaction(ReviewFixture().draft())
        #expect(throws: GitHubFailure.self) { try reopened.begin(duplicate) }
        let receipt = try reopened.confirm(previous, reviewID: 42)
        #expect(throws: GitHubFailure.self) { try reopened.discard(previous.record) }
        try reopened.begin(duplicate)
        try reopened.discard(duplicate.record)
        let records = try reopened.entries(account: "owner", repositories: ["team/app"])
        #expect(records.map(\.record.reviewID) == [42] && receipt.reviewID == 42)
        let data = try Data(contentsOf: root.appending(path: "reviews.sqlite"))
        #expect(data.range(of: Data("Unpublished note".utf8)) == nil)
    }
}
