import Foundation

extension GitHubFailure {
    static let changed = GitHubFailure("The PR or its base changed. Refresh and review the latest revision.")
    static let writeFailed = GitHubFailure("GitHub didn’t confirm the change. Refresh before retrying. Check write access, required reviews, checks and repository merge settings.")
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
    let state, mergeableState: String?
    let draft, mergeable: Bool?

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
        return MergeTarget(pull: pull, baseSHA: base.sha, sameRepository: sameRepo, state: status)
    }
}

extension GitHubClient {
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

    package func squash(_ target: MergeTarget, account: String) async throws -> String {
        guard target.canSquash else { throw GitHubFailure.changed }
        try await verify(target, account: account)
        let data = try await put(target.pull.endpoint + "/merge",
                                 ["merge_method": "squash", "sha": target.pull.headSHA])
        struct Result: Decodable { let merged: Bool; let sha: String }
        guard let result = try? JSONDecoder().decode(Result.self, from: data), result.merged,
              result.sha.wholeMatch(of: /[0-9a-f]{40}/) != nil else { throw GitHubFailure.writeFailed }
        return result.sha
    }

    package func updateBranch(_ target: MergeTarget, account: String) async throws {
        guard target.canUpdate else { throw GitHubFailure.changed }
        try await verify(target, account: account)
        _ = try await put(target.pull.endpoint + "/update-branch", ["expected_head_sha": target.pull.headSHA])
    }
}

private extension PullRequest {
    var endpoint: String { "repos/\(repository)/pulls/\(number)" }
}
