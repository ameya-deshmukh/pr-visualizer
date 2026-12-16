import Foundation
import Testing
@testable import PRCore

struct MergeTests {
    let head = String(repeating: "a", count: 40)
    let base = String(repeating: "b", count: 40)
    var pull: PullRequest {
        .init(repository: "org/project", number: 9, title: "Test", author: "dev", base: "main",
              head: "feature", headSHA: head, updatedAt: .now, isDraft: false)
    }

    func revision(_ status: String, mergeable: String = "true", fork: Bool = false) -> Data {
        Data("""
        {"number":9,"state":"open","draft":false,"mergeable":\(mergeable),"mergeable_state":"\(status)",
         "head":{"ref":"feature","sha":"\(head)","repo":{"full_name":"\(fork ? "fork" : "org")/project"}},
         "base":{"ref":"main","sha":"\(base)","repo":{"full_name":"org/project"}}}
        """.utf8)
    }

    func client(_ revision: Data, put: @escaping GitHubClient.Put = { _, _ in
        Issue.record("Unexpected write")
        return Data()
    }) -> GitHubClient {
        GitHubClient(get: { path in
            switch path {
            case "user": Data(#"{"login":"dev"}"#.utf8)
            case "repos/org/project/pulls/9": revision
            case "repos/org/project/pulls/9/files?per_page=100&page=1": Data("[]".utf8)
            default: throw GitHubFailure("Bad route")
            }
        }, put: put)
    }

    @Test func squashOnlyTheReviewedHead() async throws {
        let sha = String(repeating: "c", count: 40)
        let api = client(revision("clean")) { path, fields in
            #expect(path == "repos/org/project/pulls/9/merge")
            #expect(fields == ["merge_method": "squash", "sha": head])
            return Data(#"{"merged":true,"sha":"\#(sha)"}"#.utf8)
        }
        let review = try await api.review(for: pull)
        let target = try #require(review.target)
        #expect(target.state == .ready)
        #expect(try await api.squash(target, account: "dev") == sha)
    }

    @Test func updateIncludesExpectedHeadAndCannotWriteToFork() async throws {
        let api = client(revision("behind")) { path, fields in
            #expect(path == "repos/org/project/pulls/9/update-branch")
            #expect(fields == ["expected_head_sha": head])
            return Data()
        }
        try await api.updateBranch(api.mergeTarget(for: pull), account: "dev")
        let fork = client(revision("behind", fork: true))
        let target = try await fork.mergeTarget(for: pull)
        await #expect(throws: GitHubFailure.self) { try await fork.updateBranch(target, account: "dev") }
    }

    @Test func cannotWriteAcrossAccountRevisionOrStatusChanges() async throws {
        let json = revision("clean")
        let ready = try await client(json).mergeTarget(for: pull)
        await #expect(throws: GitHubFailure.self) { try await client(json).squash(ready, account: "other") }
        for pair in [(head, base), (base, head), ("main", "release"), ("feature", "other"),
                     ("open", "closed"), ("false", "true"), ("clean", "blocked"), ("clean", "unstable")] {
            let changed = String(decoding: json, as: UTF8.self).replacingOccurrences(of: pair.0, with: pair.1)
            let api = client(Data(changed.utf8))
            await #expect(throws: GitHubFailure.self) { try await api.squash(ready, account: "dev") }
        }
    }

    @Test func requiresPositiveMergeConfirmation() async throws {
        let api = client(revision("clean")) { _, _ in Data(#"{"merged":false,"message":"untrusted"}"#.utf8) }
        let target = try await api.mergeTarget(for: pull)
        await #expect(throws: GitHubFailure.self) { try await api.squash(target, account: "dev") }
    }

    private actor InterruptedMerge {
        let initial: Data
        let outcome: Data?
        let login: String
        let reply: Data?
        private(set) var calls: [String] = []
        private var submitted = false

        init(_ initial: Data, outcome: Data?, login: String = "dev", reply: Data? = nil) {
            self.initial = initial
            self.outcome = outcome
            self.login = login
            self.reply = reply
        }

        nonisolated var api: GitHubClient {
            GitHubClient(get: { try await self.get($0) }, put: { path, _ in try await self.put(path) })
        }

        func get(_ path: String) throws -> Data {
            calls.append(path)
            if path == "user" { return Data(#"{"login":"\#(submitted ? login : "dev")"}"#.utf8) }
            if !submitted { return initial }
            guard let outcome else { throw URLError(.notConnectedToInternet) }
            return outcome
        }

        func put(_ path: String) throws -> Data {
            calls.append(path)
            submitted = true
            guard let reply else { throw URLError(.networkConnectionLost) }
            return reply
        }
    }

    private let commit = String(repeating: "c", count: 40)
    private var completed: String {
        String(decoding: revision("clean"), as: UTF8.self)
            .replacingOccurrences(of: #""open""#, with: #""closed","merged":true,"merge_commit_sha":"\#(commit)""#)
            .replacingOccurrences(of: base, with: String(repeating: "d", count: 40))
    }

    @Test func lostOrMalformedReplyChecksTheMergeOnceWithoutResubmitting() async throws {
        let ready = try await client(revision("clean")).mergeTarget(for: pull)
        let path = "repos/org/project/pulls/9"
        for reply: Data? in [nil, Data(), Data(#"{"merged":true,"sha":"bad"}"#.utf8)] {
            let fixture = InterruptedMerge(revision("clean"), outcome: Data(completed.utf8), reply: reply)
            #expect(try await fixture.api.squash(ready, account: "dev") == commit)
            #expect(await fixture.calls == ["user", path, path + "/merge", "user", path])
        }
    }

    @Test func closedChangedOrUnreachablePRDoesNotProveAMerge() async throws {
        let ready = try await client(revision("clean")).mergeTarget(for: pull)
        let mismatches = [("closed", "open"), (#""merged":true"#, #""merged":false"#), ("feature", "other"),
                          ("main", "other"), ("org/project", "other/app"), ("\"number\":9", "\"number\":4"),
                          (head, base), (commit, "bad")]
        let outcomes = mismatches.map { Data(completed.replacingOccurrences(of: $0, with: $1).utf8) }
        for outcome: Data? in outcomes + [nil] {
            let fixture = InterruptedMerge(revision("clean"), outcome: outcome)
            await #expect(throws: UnconfirmedWrite.self) { try await fixture.api.squash(ready, account: "dev") }
            #expect(await fixture.calls.filter { $0.hasSuffix("/merge") }.count == 1)
        }
        let switched = InterruptedMerge(revision("clean"), outcome: Data(completed.utf8), login: "someone-else")
        await #expect(throws: UnconfirmedWrite.self) { try await switched.api.squash(ready, account: "dev") }
        #expect(await switched.calls.last == "user")
    }

    @Test func distinguishUnknownBlockedAndConflictingBranches() async throws {
        let waiting = try await client(revision("unknown", mergeable: "null")).mergeTarget(for: pull)
        #expect(waiting.state == .checking)
        let conflict = try await client(revision("dirty", mergeable: "false")).mergeTarget(for: pull)
        #expect(conflict.canResolve)
        let fork = try await client(revision("dirty", fork: true)).mergeTarget(for: pull)
        #expect(!fork.canResolve)
        let blocked = try await client(revision("blocked")).mergeTarget(for: pull)
        for target in [conflict, fork, blocked, waiting] {
            #expect(!target.canSquash && !target.canUpdate)
            await #expect(throws: GitHubFailure.self) { try await client(revision("clean")).squash(target, account: "dev") }
        }
    }
}
