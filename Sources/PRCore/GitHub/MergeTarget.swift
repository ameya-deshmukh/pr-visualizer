import Foundation

extension GitHubFailure {
    static let changed = GitHubFailure("The PR or its base changed. Refresh and review the latest revision.")
}

package enum WritePhase: Sendable { case verifying, submitting, confirming }
package typealias WriteProgress = @Sendable (WritePhase) async throws -> Void

package struct UnconfirmedWrite: LocalizedError {
    package var errorDescription: String? {
        "GitHub may still complete the change. Check the PR on GitHub and refresh before trying again."
    }
}

/// The exact PR and base the reviewer saw. Never infer readiness from the open PR list.
package struct MergeTarget: Sendable, Equatable {
    package enum State: String, Sendable {
        case checking, ready, unstable, behind, conflicts, blocked, draft, closed
    }

    package let pull: PullRequest
    package let baseSHA: String
    package let sameRepository: Bool
    package let state: State
    var draftID: String? = nil

    package var canMarkReady: Bool {
        (state == .draft || state == .conflicts) && pull.isDraft && draftID != nil
    }
    package var canSquash: Bool { state == .ready || state == .unstable }
    package var canUpdate: Bool { state == .behind && sameRepository }
    package var canResolve: Bool { state == .conflicts && sameRepository }
}

struct PullRevision: Decodable {
    struct Branch: Decodable {
        struct Repository: Decodable { let fullName: String }
        let sha, ref: String
        let repo: Repository?
    }
    let head: Branch
    let base: Branch?
    let number: Int?
    let nodeId: String?
    let state, mergeableState: String?
    let draft, mergeable: Bool?
    let merged: Bool?
    let mergeCommitSha: String?

    func target(for pull: PullRequest) -> MergeTarget? {
        guard let base, let state, let draft, number == pull.number,
              base.repo?.fullName.lowercased() == pull.repository.lowercased(),
              head.sha == pull.headSHA, head.ref == pull.head, base.ref == pull.base,
              head.sha.wholeMatch(of: /[0-9a-f]{40}/) != nil,
              base.sha.wholeMatch(of: /[0-9a-f]{40}/) != nil else { return nil }
        let sameRepo = head.repo?.fullName.lowercased() == pull.repository.lowercased()
        let status: MergeTarget.State
        if state != "open" { status = .closed }
        else if mergeable == false || mergeableState == "dirty" { status = .conflicts }
        else if draft || pull.isDraft { status = .draft }
        else if mergeable == nil || mergeableState == "unknown" { status = .checking }
        else {
            status = switch mergeableState {
            case "clean", "has_hooks": .ready
            case "unstable": .unstable
            case "behind": .behind
            default: .blocked
            }
        }
        let draftID = draft ? nodeId?.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        return MergeTarget(pull: pull, baseSHA: base.sha, sameRepository: sameRepo, state: status,
                           draftID: draftID == "" ? nil : draftID)
    }
}

extension GitHubClient {
    static func checkWriteStatus(_ status: Int?) throws {
        switch status {
        case 200, 202: return
        case 401: throw GitHubFailure("GitHub rejected your credentials. Reconnect your account.")
        case 403, 404: throw GitHubFailure("Check repository access, write permissions and GitHub rate limits.")
        case 405: throw GitHubFailure("GitHub blocked the merge. Check required reviews, checks and squash settings.")
        case 409, 422: throw GitHubFailure.changed
        case 429: throw GitHubFailure("GitHub’s rate limit was reached. Wait before refreshing.")
        default: throw UnconfirmedWrite()
        }
    }

    private func submit(_ path: String, _ fields: [String: String]) async throws -> Data {
        try Task.checkCancellation()
        do { return try await put(path, fields) }
        catch let rejection as GitHubFailure { throw rejection }
        catch {
            try Task.checkCancellation()
            throw UnconfirmedWrite()
        }
    }

    package func mergeTarget(for pull: PullRequest) async throws -> MergeTarget {
        guard Self.isValidRepository(pull.repository), pull.number > 0 else { throw GitHubFailure.changed }
        let live: PullRevision = try await decode(pull.endpoint)
        guard let target = live.target(for: pull) else { throw GitHubFailure.changed }
        return target
    }

    func verify(_ target: MergeTarget, account: String) async throws {
        guard !account.isEmpty, try await login() == account else {
            throw GitHubFailure("The GitHub account changed. Reconnect before continuing.")
        }
        guard try await mergeTarget(for: target.pull) == target else { throw GitHubFailure.changed }
        try Task.checkCancellation()
    }

    package func squash(_ target: MergeTarget, account: String, progress: WriteProgress = { _ in }) async throws -> String {
        guard target.canSquash else { throw GitHubFailure.changed }
        try await verify(target, account: account)
        try await progress(.submitting)
        do { return try await submitSquash(target) }
        catch is UnconfirmedWrite {
            try await progress(.confirming)
            return try await confirmMerge(target, account: account)
        }
    }

    func readAfterWrite(_ target: MergeTarget, account: String) async throws -> PullRevision {
        do {
            guard try await login() == account else { throw UnconfirmedWrite() }
            return try await decode(target.pull.endpoint)
        } catch {
            try Task.checkCancellation()
            throw UnconfirmedWrite()
        }
    }

    private func confirmMerge(_ target: MergeTarget, account: String) async throws -> String {
        let live = try await readAfterWrite(target, account: account)
        // A merge advances the base. Check the destination branch and the exact reviewed head.
        guard live.target(for: target.pull)?.sameRepository == target.sameRepository,
              live.state == "closed", live.merged == true,
              let sha = live.mergeCommitSha, sha.wholeMatch(of: /[0-9a-f]{40}/) != nil else {
            throw UnconfirmedWrite()
        }
        return sha
    }

    private func submitSquash(_ target: MergeTarget) async throws -> String {
        let data = try await submit(target.pull.endpoint + "/merge",
                                    ["merge_method": "squash", "sha": target.pull.headSHA])
        struct Result: Decodable { let merged: Bool; let sha: String? }
        guard let result = try? JSONDecoder().decode(Result.self, from: data) else { throw UnconfirmedWrite() }
        guard result.merged else { throw GitHubFailure("GitHub declined the merge. Check the PR and refresh.") }
        guard let sha = result.sha, sha.wholeMatch(of: /[0-9a-f]{40}/) != nil else { throw UnconfirmedWrite() }
        return sha
    }

    package func updateBranch(_ target: MergeTarget, account: String, progress: WriteProgress = { _ in }) async throws {
        guard target.canUpdate else { throw GitHubFailure.changed }
        try await verify(target, account: account)
        try await progress(.submitting)
        _ = try await submit(target.pull.endpoint + "/update-branch", ["expected_head_sha": target.pull.headSHA])
    }
}

private extension PullRequest {
    var endpoint: String { "repos/\(repository)/pulls/\(number)" }
}
