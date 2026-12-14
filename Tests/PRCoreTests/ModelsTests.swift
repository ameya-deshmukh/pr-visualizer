import Foundation
import Testing
@testable import PRCore

@Test func repositoryAndNumberIdentifyPullAcrossUpdates() {
    func pull(_ repository: String, _ sha: String) -> PullRequest {
        PullRequest(repository: repository, number: 42, title: "Add search", author: "dev",
                    base: "main", head: "search", headSHA: sha, updatedAt: .now, isDraft: false)
    }
    let original = pull("Paper/Editor", "abc")
    #expect(original.id == pull("paper/editor", "def").id)
    #expect(original.id != pull("paper/mobile", "abc").id)
    #expect(original.url?.absoluteString == "https://github.com/Paper/Editor/pull/42")
}
