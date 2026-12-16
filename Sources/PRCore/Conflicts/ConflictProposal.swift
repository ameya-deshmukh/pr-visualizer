import Foundation

/// The reviewed edits are immutable. Only this proposal can publish its prepared merge.
package struct ConflictProposal: Sendable {
    package let target: MergeTarget
    package let edits: [ConflictEdit]
    private let account: String
    private let github: GitHubClient
    private let repository: BareRepository
    private let files: [ConflictFile]

    package init(target: MergeTarget, source: GitHubSource, account: String, runner: HarnessClient) async throws {
        guard target.canResolve else { throw ConflictError.unsupported }
        let github = GitHubClient(source: source)
        try await github.verify(target, account: account)
        let repository = try BareRepository(source: source)
        let files = try await repository.prepare(target: target, remote: "https://github.com/\(target.pull.repository).git")
        let edits = try await runner.resolve(files, title: target.pull.title)
        try Task.checkCancellation()
        self.target = target
        self.account = account
        self.github = github
        self.repository = repository
        self.files = files
        self.edits = edits
    }

    package func publish(progress: WriteProgress = { _ in }) async throws -> String {
        let commit = try await repository.commit(files: files, edits: edits, target: target, account: account)
        try await github.verify(target, account: account)
        try await progress(.submitting)
        try await repository.push(commit, for: target)
        return commit
    }
}
