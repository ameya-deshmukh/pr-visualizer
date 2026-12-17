import Foundation
import Testing
@testable import PRCore

struct MarkReadyTests {
    let pull = PullRequest(repository: "org/app", number: 8, title: "Sync", author: "dev", base: "main",
                           head: "sync", headSHA: String(repeating: "a", count: 40), updatedAt: .now, isDraft: true)
    let base = String(repeating: "b", count: 40)

    private func revision(draft: Bool, id: String = "PR_8") -> String {
        """
        {"number":8,"node_id":"\(id)","state":"open","draft":\(draft),"mergeable":true,"mergeable_state":"blocked",
         "head":{"ref":"sync","sha":"\(pull.headSHA)","repo":{"full_name":"fork/app"}},
         "base":{"ref":"main","sha":"\(base)","repo":{"full_name":"org/app"}}}
        """
    }

    private func preview(_ json: String) async throws -> MergeTarget {
        try await GitHubClient { _ in Data(json.utf8) }.mergeTarget(for: pull)
    }

    @Test func onlyTheReviewedOpenDraftCanBeSubmitted() async throws {
        let json = revision(draft: true)
        let target = try await preview(json)
        #expect(target.canMarkReady && !target.canSquash && !target.sameRepository)
        #expect(try await !preview(revision(draft: false)).canMarkReady)
        #expect(try await !preview(revision(draft: true, id: " ")).canMarkReady)
        for (from, to) in [("PR_8", "PR_9"), ("open", "closed"), ("true", "false"), ("dev", "other"),
                           (pull.headSHA, base), (base, pull.headSHA), ("sync", "work"), ("main", "release"),
                           ("org/app", "org/other"), (#""number":8"#, #""number":9"#)] {
            let api = GitHubClient(get: { path in
                let value = path == "user" ? #"{"login":"dev"}"# : json
                return Data(value.replacingOccurrences(of: from, with: to).utf8)
            }, graphql: { _ in
                Issue.record("A stale target reached GitHub")
                throw UnconfirmedWrite()
            })
            await #expect(throws: GitHubFailure.self) { try await api.markReady(target, account: "dev") }
        }
    }

    private actor Server {
        let initial: String
        let after: String
        let response: InboxResponse?
        private(set) var posts: [Data] = []
        init(_ initial: String, _ after: String, response: InboxResponse? = nil) {
            self.initial = initial
            self.after = after
            self.response = response
        }
        nonisolated var api: GitHubClient {
            GitHubClient(get: { await self.read($0) }, graphql: { try await self.send($0) })
        }
        func read(_ path: String) -> Data {
            if path == "user" { return Data(#"{"login":"dev"}"#.utf8) }
            #expect(path == "repos/org/app/pulls/8")
            return Data((posts.isEmpty ? initial : after).utf8)
        }
        func send(_ body: Data) throws -> InboxResponse {
            posts.append(body)
            guard let response else { throw URLError(.networkConnectionLost) }
            return response
        }
    }

    @Test func lostReplyChecksReadinessOnceAndKeepsMergeRules() async throws {
        let initial = revision(draft: true)
        let server = Server(initial, revision(draft: false))
        let current = try await server.api.markReady(preview(initial), account: "dev")
        #expect(!current.pull.isDraft && !current.canMarkReady && current.state == .blocked)
        let posts = await server.posts
        try #require(posts.count == 1)
        let payload = try #require(JSONSerialization.jsonObject(with: posts[0]) as? [String: Any])
        #expect(payload["variables"] as? [String: String] == ["id": "PR_8"])
        #expect((payload["query"] as? String)?.contains("markPullRequestReadyForReview(input: {pullRequestId: $id})") == true)
    }

    @Test func unchangedOrDifferentRevisionCannotConfirmSuccess() async throws {
        let initial = revision(draft: true)
        let ready = revision(draft: false)
        let target = try await preview(initial)
        for after in [initial, ready.replacingOccurrences(of: pull.headSHA, with: base),
                      ready.replacingOccurrences(of: base, with: pull.headSHA), revision(draft: false, id: "PR_9")] {
            let server = Server(initial, after, response: InboxResponse(status: 200, data: Data("{}".utf8)))
            await #expect(throws: UnconfirmedWrite.self) { try await server.api.markReady(target, account: "dev") }
            #expect(await server.posts.count == 1)
        }
    }

    @Test func handlesBothHTTPAndGraphQLRejections() async throws {
        let json = revision(draft: true)
        let target = try await preview(json)
        let denied = Data(#"{"errors":[{"type":"FORBIDDEN","message":"untrusted"}]}"#.utf8)
        for response in [InboxResponse(status: 403), InboxResponse(status: 200, data: denied)] {
            let server = Server(json, json, response: response)
            await #expect(throws: GitHubFailure.self) { try await server.api.markReady(target, account: "dev") }
            #expect(await server.posts.count == 1)
        }
    }
}
