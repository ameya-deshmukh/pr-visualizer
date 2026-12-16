import Foundation

package enum ReviewVerdict: String, CaseIterable, Codable, Sendable {
    case approve = "Looks good", changes = "Needs changes", comment = "Comment"
}

package enum ReviewReason: String, CaseIterable, Codable, Sendable {
    case bug = "Bug", missingTest = "Missing test", approach = "Wrong approach", scope = "Scope", style = "Style"
}

package struct ReviewDraft: Sendable {
    package let pull: PullRequest
    package let baseSHA, account: String
    package let verdict: ReviewVerdict
    package let note: String
    package let reason: ReviewReason?
    package let agent: String?

    package init(pull: PullRequest, baseSHA: String, account: String, verdict: ReviewVerdict,
                 note: String, reason: ReviewReason? = nil, agent: String? = nil) {
        self.pull = pull
        self.baseSHA = baseSHA
        self.account = account
        self.verdict = verdict
        self.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        self.reason = verdict == .changes ? reason : nil
        self.agent = agent
    }

    package var event: String {
        if pull.isDraft || account.lowercased() == pull.author.lowercased() { return "COMMENT" }
        switch verdict {
        case .approve: return "APPROVE"
        case .changes: return "REQUEST_CHANGES"
        case .comment: return "COMMENT"
        }
    }

    package var body: String {
        if verdict == .comment { return note }
        let header = verdict.rawValue + (reason.map { " · \($0.rawValue)" } ?? "")
        return note.isEmpty ? header : "\(header)\n\n\(note)"
    }

    var identityIssue: String? {
        guard GitHubClient.isValidRepository(pull.repository), pull.number > 0,
              account.wholeMatch(of: /[a-zA-Z0-9][a-zA-Z0-9_-]*/) != nil,
              baseSHA.wholeMatch(of: /[a-f0-9]{40}/) != nil,
              pull.headSHA.wholeMatch(of: /[a-f0-9]{40}/) != nil else {
            return "Refresh the PR to verify its repository, account and revisions."
        }
        return nil
    }

    package var issue: String? {
        if let identityIssue { return identityIssue }
        if verdict == .changes && reason == nil { return "Choose a reason for requesting changes." }
        if verdict != .approve && note.isEmpty { return "Enter a review note." }
        return nil
    }

    var payload: [String: String] { ["event": event, "body": body, "commit_id": pull.headSHA] }

    func verify(using github: GitHubClient) async throws {
        if let issue { throw GitHubFailure(issue) }
        guard try await github.login().lowercased() == account.lowercased() else {
            throw GitHubFailure("The GitHub account changed. Reconnect before reviewing.")
        }
        let live: ReviewTarget = try await github.decode("repos/\(pull.repository)/pulls/\(pull.number)")
        guard live.author.lowercased() == pull.author.lowercased(),
              live.revision.state == "open", live.revision.draft == pull.isDraft,
              live.revision.target(for: pull)?.baseSHA == baseSHA else { throw GitHubFailure.changed }
        try Task.checkCancellation()
    }
}

private struct ReviewTarget: Decodable {
    let revision: PullRevision
    let author: String

    init(from decoder: Decoder) throws {
        struct Identity: Decodable {
            struct User: Decodable { let login: String }
            let user: User
        }
        revision = try PullRevision(from: decoder)
        author = try Identity(from: decoder).user.login
    }
}
