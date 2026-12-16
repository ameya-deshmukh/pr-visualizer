import Foundation
import Testing
@testable import PRCore

private actor PollFixture {
    var replies: [InboxResponse] = []
    var account = "me"
    private(set) var requests: [InboxRequest] = []

    func enqueue(_ responses: InboxResponse...) { replies += responses }
    func switchUser() { account = "other" }

    func send(_ request: InboxRequest) throws -> InboxResponse {
        if request.query != nil { throw URLError(.notConnectedToInternet) }
        requests.append(request)
        if request.path == "user" { return .init(status: 200, data: Data(#"{"login":"\#(account)"}"#.utf8)) }
        guard !replies.isEmpty else { throw URLError(.notConnectedToInternet) }
        return replies.removeFirst()
    }
}

struct InboxSyncTests {
    private func page(_ range: ClosedRange<Int>, tag: String) -> InboxResponse {
        let rows = range.map { number in
            """
            {"number":\(number),"title":"Update","base":{"ref":"main"},"head":{"ref":"work","sha":"abc"},
             "updated_at":"2026-01-01T00:00:00Z"}
            """
        }
        return InboxResponse(status: 200, data: Data("[\(rows.joined(separator: ","))]".utf8)) {
            $0 == "etag" ? "\"\(tag)\"" : nil
        }
    }

    @Test func pagesAreConditionalAndAPartialFetchCannotReplaceTheLastGoodList() async throws {
        let api = PollFixture()
        let sync = InboxSync { try await api.send($0) }
        let repo = "org/app"
        await api.enqueue(page(1...100, tag: "one"), page(100...102, tag: "two"))
        let first = try await sync.load(account: "me", repositories: [repo])
        #expect(first.pulls.count == 102)
        await api.enqueue(.init(status: 304), .init(status: 502))
        let failed = try await sync.load(account: "me", repositories: [repo])
        #expect(failed.staleRepositories == [repo] && failed.pulls == first.pulls)
        #expect(await api.requests.suffix(2).map(\.etag) == ["\"one\"", "\"two\""])
        await api.enqueue(page(8...9, tag: "new"))
        let smaller = try await sync.load(account: "me", repositories: [repo])
        #expect(smaller.pulls.map(\.number) == [8, 9])
        #expect(smaller.staleRepositories.isEmpty)
    }

    @Test func keepOnlySelectedRepositoriesForTheVerifiedAccount() async throws {
        let api = PollFixture()
        let sync = InboxSync { try await api.send($0) }
        await api.enqueue(page(1...2, tag: "a"), page(3...5, tag: "b"), .init(status: 304))
        _ = try await sync.load(account: "me", repositories: ["org/a", "org/b"])
        let left = try await sync.load(account: "me", repositories: ["org/a"])
        #expect(left.pulls.map(\.number) == [1, 2])
        await api.switchUser()
        await #expect(throws: GitHubFailure.self) { try await sync.load(account: "me", repositories: ["org/a"]) }
        let next = try await sync.load(account: "other", repositories: ["org/a"])
        #expect(next.pulls.isEmpty)
        #expect(await api.requests.last?.etag == nil)
    }

    @Test func throttleStopsSubsequentRequestsEvenOnManualRefresh() async throws {
        let api = PollFixture()
        let start = Date()
        let sync = InboxSync(now: { start }) { try await api.send($0) }
        await api.enqueue(.init(status: 429) { $0 == "retry-after" ? "90" : nil })
        for _ in 0..<2 {
            let snapshot = try await sync.load(account: "me", repositories: ["org/a", "org/b"])
            #expect(snapshot.retryAfter == start.addingTimeInterval(90))
            #expect(snapshot.staleRepositories.count == 2 && !snapshot.warnings.isEmpty)
        }
        #expect(await api.requests.count == 2)
    }

    @Test func keepTheLastSuccessfulPageWhenItUsesTheRemainingQuota() async throws {
        let api = PollFixture()
        let sync = InboxSync(now: { Date(timeIntervalSince1970: 100) }) { try await api.send($0) }
        let headers = ["x-ratelimit-remaining": "0", "x-ratelimit-reset": "200"]
        await api.enqueue(.init(status: 200, data: page(1...2, tag: "a").data) { headers[$0] })
        let snapshot = try await sync.load(account: "me", repositories: ["org/a", "org/b"])
        #expect(snapshot.pulls.count == 2 && snapshot.staleRepositories == ["org/b"])
        #expect(snapshot.retryAfter == Date(timeIntervalSince1970: 200))
        #expect(await api.requests.count == 2)
    }

    @Test func rateLimitedResponseKeepsRowsWhileRevokedPermissionClearsThem() async throws {
        let api = PollFixture()
        for status in ["secondary rate limit", "forbidden"] {
            let sync = InboxSync { try await api.send($0) }
            await api.enqueue(page(1...2, tag: "a"), .init(status: 403, data: Data(status.utf8)))
            _ = try await sync.load(account: "me", repositories: ["org/app"])
            let snapshot = try await sync.load(account: "me", repositories: ["org/app"])
            #expect(snapshot.pulls.isEmpty == (status == "forbidden"))
            #expect((snapshot.retryAfter == nil) == (status == "forbidden"))
        }
    }
}
