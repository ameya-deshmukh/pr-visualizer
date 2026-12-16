import Foundation
import Testing
@testable import PRCore

struct ReviewFixture {
    let head = String(repeating: "a", count: 40)
    let base = String(repeating: "b", count: 40)
    let path = "repos/team/app/pulls/4"
    var revision: String {
        """
        {"number":4,"state":"open","user":{"login":"dev"},"draft":false,
         "head":{"ref":"feature","sha":"\(head)","repo":{"full_name":"fork/app"}},
         "base":{"ref":"main","sha":"\(base)","repo":{"full_name":"team/app"}}}
        """
    }

    func draft(_ verdict: ReviewVerdict = .approve, author: String = "dev", isDraft: Bool = false,
               note: String = "", reason: ReviewReason? = nil) -> ReviewDraft {
        let pull = PullRequest(repository: "team/app", number: 4, title: "Test", author: author,
                               base: "main", head: "feature", headSHA: head, updatedAt: .now, isDraft: isDraft)
        return ReviewDraft(pull: pull, baseSHA: base, account: "owner", verdict: verdict,
                           note: note, reason: reason, agent: "private-agent")
    }
}

struct ReviewDraftTests {
    let fixture = ReviewFixture()

    @Test func onlyConfirmedTextAndRevisionGoToGitHub() {
        let own = fixture.draft(.changes, author: "Owner", note: " Add a case. ", reason: .missingTest)
        #expect(own.issue == nil)
        #expect(own.payload == ["event": "COMMENT", "body": "Needs changes · Missing test\n\nAdd a case.",
                                "commit_id": fixture.head])
        #expect(fixture.draft(author: "owner").body == "Looks good")
        #expect(fixture.draft(author: "owner").event == "COMMENT")
        #expect(fixture.draft(isDraft: true).event == "COMMENT")
        #expect(fixture.draft().event == "APPROVE")
        #expect(fixture.draft(.changes, note: "Fix.", reason: .bug).event == "REQUEST_CHANGES")
        #expect(fixture.draft(.changes, note: "Needs edits").issue != nil)
        #expect(fixture.draft(.changes, note: " ", reason: .bug).issue != nil)
        #expect(fixture.draft(.comment, note: "\n").issue != nil)
        #expect(fixture.draft(.comment, note: "Hi", reason: .scope).body == "Hi")
    }

    @Test func verificationRejectsChangedIdentitiesBranchesAndState() async throws {
        let json = fixture.revision
        func client(_ revision: String, login: String = "owner") -> GitHubClient {
            GitHubClient { path in
                if path == "user" { return Data(#"{"login":"\#(login)"}"#.utf8) }
                #expect(path == fixture.path)
                return Data(revision.utf8)
            }
        }
        let draft = fixture.draft()
        try await draft.verify(using: client(json))
        await #expect(throws: GitHubFailure.self) { try await draft.verify(using: client(json, login: "other")) }
        for (old, new) in [("dev", "owner"), ("feature", "other"), ("main", "other"), ("4", "5"),
                           ("open", "closed"), ("false", "true"), ("team/app", "other/app"),
                           (fixture.head, fixture.base), (fixture.base, fixture.head)] {
            let changed = json.replacingOccurrences(of: old, with: new)
            await #expect(throws: GitHubFailure.self) { try await draft.verify(using: client(changed)) }
        }
    }
}
