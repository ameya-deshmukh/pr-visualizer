import Foundation
import Testing
@testable import PRCore

extension ReviewFixture {
    var receipt: String {
        #"{"id":42,"state":"APPROVED","user":{"login":"Owner"},"body":"Looks good","commit_id":"\#(head)"}"#
    }
}

struct ReviewReceiptTests {
    let fixture = ReviewFixture()

    @Test func receiptsMustIdentifyTheSameReviewerCommitBodyAndEvent() throws {
        let transaction = ReviewTransaction(fixture.draft())
        #expect(try transaction.receiptID(Data(fixture.receipt.utf8)) == 42)
        for (old, new) in [("Owner", "other"), (fixture.head, fixture.base), ("Looks good", "Unrelated"),
                           ("APPROVED", "PENDING"), ("APPROVED", "DISMISSED"), ("42", "0")] {
            let mismatch = fixture.receipt.replacingOccurrences(of: old, with: new)
            #expect(throws: UnconfirmedWrite.self) { try transaction.receiptID(Data(mismatch.utf8)) }
        }
        let own = ReviewTransaction(fixture.draft(author: "Owner"))
        let commented = fixture.receipt.replacingOccurrences(of: "APPROVED", with: "COMMENTED")
        #expect(try own.receiptID(Data(commented.utf8)) == 42)
    }

    @Test func recoveryReadsAllPagesAndRequiresOneUnambiguousMatch() async throws {
        let transaction = ReviewTransaction(fixture.draft())
        func client(_ matches: [String]) -> GitHubClient {
            GitHubClient { path in
                if path == "user" { return Data(#"{"login":"owner"}"#.utf8) }
                let first = Array(repeating: #"{"id":1,"user":null}"#, count: 100)
                let rows = path == fixture.path + "/reviews?per_page=100&page=1" ? first : matches
                return Data("[\(rows.joined(separator: ","))]".utf8)
            }
        }
        #expect(try await transaction.findReceipt(using: client([])) == nil)
        #expect(try await transaction.findReceipt(using: client([fixture.receipt])) == 42)
        let duplicate = fixture.receipt.replacingOccurrences(of: "42", with: "43")
        await #expect(throws: GitHubFailure.self) {
            try await transaction.findReceipt(using: client([fixture.receipt, duplicate]))
        }
    }
}
