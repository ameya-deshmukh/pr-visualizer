import Foundation
import Testing
@testable import PRCore

private actor MetadataFixture {
    let sha = String(repeating: "a", count: 40)
    var batches: [String] = []
    var unchanged = false

    func next(_ statuses: String...) { batches += statuses }

    func send(_ request: InboxRequest) throws -> InboxResponse {
        if request.path == "user" { return .init(status: 200, data: Data(#"{"login":"owner"}"#.utf8)) }
        if let query = request.query {
            let payload = try JSONDecoder().decode([String: String].self, from: query)
            let text = try #require(payload["query"])
            #expect(text.contains("p9:pullRequest(number:9)") && text.contains("reviewThreads"))
            guard !batches.isEmpty else { throw URLError(.notConnectedToInternet) }
            let state = batches.removeFirst()
            if state == "THROTTLE" {
                return .init(status: 200, data: Data(#"{"errors":[{"type":"RATE_LIMITED"}]}"#.utf8))
            }
            let changed = String(repeating: "c", count: 40)
            return .init(status: 200, data: Data("""
                {"data":{"viewer":{"login":"\(state == "SWITCH" ? "other" : "owner")"},"repository":{"p9":{
                  "repository":{"nameWithOwner":"team/app"},"number":9,"state":"OPEN","isDraft":false,
                  "headRefName":"feature","baseRefName":"main","headRefOid":"\(state == "RACE" ? changed : sha)",
                  "baseRefOid":"\(String(repeating: "b", count: 40))","changedFiles":4,"additions":80,"deletions":2,
                  "mergeStateStatus":"BLOCKED","reviewDecision":"REVIEW_REQUIRED",
                  "commits":{"nodes":[{"commit":{"oid":"\(state == "OLD" ? changed : sha)",
                    "statusCheckRollup":{"state":"\(state)"}}}]},
                  "reviewThreads":{"pageInfo":{"hasNextPage":\(state == "MORE")},"nodes":[
                    {"isResolved":false,"isOutdated":false},{"isResolved":true,"isOutdated":false},
                    {"isResolved":false,"isOutdated":true}]}
                }}}}
                """.utf8))
        }
        if unchanged {
            #expect(request.etag == #""tag""#)
            return .init(status: 304)
        }
        unchanged = true
        return .init(status: 200, data: Data("""
            [{"number":9,"title":"Update","head":{"sha":"\(sha)","ref":"feature"},
            "base":{"ref":"main"},"updated_at":"2026-12-01T00:00:00Z"}]
            """.utf8)) { $0 == "etag" ? #""tag""# : nil }
    }
}

struct InboxMetadataTests {
    @Test func checksCanChangeWithoutListChangesAndOldStatusesNeverFollowANewRevision() async throws {
        let api = MetadataFixture()
        await api.next("PENDING", "SUCCESS", "RACE", "OLD", "MORE", "SWITCH")
        let sync = InboxSync { try await api.send($0) }
        func load() async throws -> InboxSnapshot { try await sync.load(account: "owner", repositories: ["team/app"]) }
        let key = "team/app#9"
        let pending = try await load()
        let facts = try #require(pending.facts[key])
        #expect(facts.checks == "PENDING" && facts.unresolved == 1 && facts.decision == "REVIEW_REQUIRED")
        #expect(facts.fileCount == 4 && facts.additions == 80 && facts.deletions == 2)
        #expect(pending.warnings.isEmpty)
        #expect(try await load().facts[key]?.checks == "SUCCESS")
        let raced = try await load()
        #expect(raced.facts.isEmpty && !raced.warnings.isEmpty)
        #expect(try await load().facts[key]?.checks == nil)
        #expect(try await load().facts[key]?.unresolved == nil)
        await #expect(throws: GitHubFailure.self) { try await load() }
    }

    @Test func partialOrMissingMetadataPreservesRowsAndHonorsGraphQLBackoff() async throws {
        let api = MetadataFixture()
        let now = Date()
        let sync = InboxSync(now: { now }) { try await api.send($0) }
        let offline = try await sync.load(account: "owner", repositories: ["team/app"])
        #expect(offline.pulls.count == 1 && offline.facts.isEmpty && !offline.warnings.isEmpty)
        await api.next("THROTTLE")
        let limited = try await sync.load(account: "owner", repositories: ["team/app"])
        #expect(limited.retryAfter == now.addingTimeInterval(60))
        #expect(limited.pulls == offline.pulls)
    }
}
