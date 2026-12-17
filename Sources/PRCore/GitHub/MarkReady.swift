import Foundation

extension GitHubClient {
    package func markReady(_ target: MergeTarget, account: String,
                           progress: WriteProgress = { _ in }) async throws -> MergeTarget {
        guard target.canMarkReady, let id = target.draftID else { throw GitHubFailure.changed }
        let payload = try JSONSerialization.data(withJSONObject: [
            "query": """
            mutation MarkReady($id: ID!) {
              markPullRequestReadyForReview(input: {pullRequestId: $id}) { pullRequest { id } }
            }
            """,
            "variables": ["id": id]
        ])
        // GitHub only accepts a PR ID here. Check both revisions immediately before and after.
        try await verify(target, account: account)
        try await progress(.submitting)
        try Task.checkCancellation()
        let response: InboxResponse?
        do { response = try await graphql(payload) }
        catch {
            try Task.checkCancellation()
            response = nil
        }
        if let response { try Self.checkReadyRejection(response) }

        try await progress(.confirming)
        let live = try await readAfterWrite(target, account: account)
        var pull = target.pull
        pull.isDraft = false
        guard live.nodeId == id, live.state == "open", live.draft == false,
              let current = live.target(for: pull), current.baseSHA == target.baseSHA,
              current.sameRepository == target.sameRepository else { throw UnconfirmedWrite() }
        return current
    }

    private static func checkReadyRejection(_ response: InboxResponse) throws {
        if response.status == 405 {
            throw GitHubFailure("GitHub blocked the draft change. Check your access and refresh.")
        } else if (400..<500).contains(response.status) {
            try checkWriteStatus(response.status)
        }
        guard response.status == 200 else { return }
        struct Reply: Decodable {
            struct Failure: Decodable { let type: String? }
            let errors: [Failure]?
        }
        guard let errors = try? JSONDecoder().decode(Reply.self, from: response.data).errors,
              !errors.isEmpty else { return }
        switch errors.first?.type {
        case "FORBIDDEN":
            throw GitHubFailure("GitHub denied this change. Use the PR author’s account or one with write access, and check the token’s permissions.")
        case "RATE_LIMITED": try checkWriteStatus(429)
        case "INTERNAL", "SERVICE_UNAVAILABLE": return
        default: throw GitHubFailure("GitHub couldn’t mark this draft ready. Check the PR and your permissions, then refresh.")
        }
    }
}
