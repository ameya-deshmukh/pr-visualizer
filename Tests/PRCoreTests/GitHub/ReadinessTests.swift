import Foundation
import Testing
@testable import PRCore

struct ReadinessTests {
    let pull = PullRequest(repository: "team/editor", number: 82, title: "Edit", author: "dev", base: "main",
                           head: "work", headSHA: String(repeating: "a", count: 40), updatedAt: .now, isDraft: true)
    let base = String(repeating: "b", count: 40)

    private func inspect(_ contexts: String, more: Bool = false, viewer: String = "nora",
                         revision: String? = nil, destination: String? = nil) async throws -> ReviewReadiness {
        let api = GitHubClient(get: { _ in throw InboxResponse.invalid }, graphql: { payload in
            let query = try #require(JSONDecoder().decode([String: String].self, from: payload)["query"])
            #expect(query.contains("isRequired(pullRequestNumber:82)") && !query.contains("mutation"))
            let data = """
            {"data":{"viewer":{"login":"\(viewer)"},"repository":{"p82":{
             "repository":{"nameWithOwner":"team/editor"},"number":82,"state":"OPEN","isDraft":true,
             "headRefName":"work","baseRefName":"main","headRefOid":"\(pull.headSHA)",
             "baseRefOid":"\(destination ?? base)","changedFiles":4,"additions":18,"deletions":2,
             "mergeStateStatus":"BLOCKED","reviewDecision":"REVIEW_REQUIRED",
             "reviewRequests":{"nodes":[{"requestedReviewer":{"login":"nora"}},{"requestedReviewer":{"slug":"editors"}}]},
             "commits":{"nodes":[{"commit":{"oid":"\(revision ?? pull.headSHA)","statusCheckRollup":{
              "state":"FAILURE","contexts":{"nodes":[\(contexts)],"pageInfo":{"hasNextPage":\(more)}}}}}]}
            }}}}
            """
            return InboxResponse(status: 200, data: Data(data.utf8))
        })
        return try await api.readiness(for: pull, baseSHA: base, account: "nora")
    }

    @Test func identifiesRequiredFailuresWithoutTrustingExternalLinks() async throws {
        let report = try await inspect("""
        {"name":"Lint","status":"IN_PROGRESS","isRequired":true},
        {"context":"Docs","state":"ERROR","isRequired":false,"description":"Link expired"},
        {"name":"Editor tests","conclusion":"FAILURE","isRequired":true,"permalink":"https://github.com/team/editor/actions/runs/1",
         "annotations":{"nodes":[{"path":"File.swift","location":{"start":{"line":46}},"message":"Unexpected draft","annotationLevel":"FAILURE"}]}},
        {"name":"Build","conclusion":"SUCCESS","isRequired":false,"permalink":"https://github.com@outside.example/path"}
        """)
        #expect(report.reviewers == ["nora", "editors"] && !report.partial)
        #expect(report.facts.decision == "REVIEW_REQUIRED")
        #expect(report.checks.map(\.result) == [.failed, .failed, .pending, .passed])
        let first = try #require(report.checks.first)
        #expect(first.label == "Editor tests" && first.isRequired == true)
        #expect(first.detail == "File.swift:46\nUnexpected draft")
        #expect(first.link(for: pull)?.path == "/team/editor/actions/runs/1")
        #expect(report.checks.last?.link(for: pull)?.path == "/team/editor/pull/82/checks")
    }

    @Test func missingDetailsAndMismatchesDoNotImplyReadiness() async throws {
        #expect(try await inspect("null").partial)
        #expect(try await inspect("", more: true).partial)
        #expect(try await inspect(#"{"name":"Job","status":"NEW"}"#).partial)
        await #expect(throws: GitHubFailure.self) { try await inspect("", viewer: "other") }
        await #expect(throws: GitHubFailure.self) { try await inspect("", revision: base) }
        await #expect(throws: GitHubFailure.self) { try await inspect("", destination: pull.headSHA) }
    }
}
