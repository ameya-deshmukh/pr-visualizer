import Foundation

package struct InboxFacts: Equatable, Sendable {
    package let baseSHA: String
    package let checks, decision: String?
    package let unresolved: Int?
    package let additions, deletions, fileCount: Int
    package let mergeState: String?

    package init(baseSHA: String, checks: String? = nil, decision: String? = nil, unresolved: Int? = nil,
                 additions: Int = 0, deletions: Int = 0, fileCount: Int = 0, mergeState: String? = nil) {
        self.baseSHA = baseSHA
        (self.checks, self.decision) = (checks, decision)
        self.unresolved = unresolved
        (self.additions, self.deletions, self.fileCount) = (additions, deletions, fileCount)
        self.mergeState = mergeState
    }
}

package struct InboxSnapshot: Sendable {
    package let pulls: [PullRequest]
    package let facts: [String: InboxFacts]
    package let warnings: [String]
    package let staleRepositories: Set<String>
    package let retryAfter: Date?

    package init(pulls: [PullRequest] = [], facts: [String: InboxFacts] = [:], warnings: [String] = [],
                 staleRepositories: Set<String> = [], retryAfter: Date? = nil) {
        (self.pulls, self.facts, self.warnings) = (pulls, facts, warnings)
        self.staleRepositories = staleRepositories
        self.retryAfter = retryAfter
    }
}

package actor InboxSync {
    typealias Send = @Sendable (InboxRequest) async throws -> InboxResponse
    private struct Page {
        let etag: String?
        let pulls: [PullRequest]
    }
    private enum Failure: Error { case identity, paused, denied }
    private let send: Send
    private let now: @Sendable () -> Date
    private var pages: [String: [Page]] = [:]
    private var owner: String?
    private var loading = false
    private var earliestPoll = Date.distantPast
    private var backoff: TimeInterval = 60

    package init(source: GitHubSource) {
        self.init { try await $0.send(using: source) }
    }

    init(now: @escaping @Sendable () -> Date = { .now }, send: @escaping Send) {
        (self.now, self.send) = (now, send)
    }

    package func load(account: String, repositories: [String]) async throws -> InboxSnapshot {
        guard !loading else { throw GitHubFailure("An inbox refresh is already running.") }
        loading = true
        defer { loading = false }
        guard !account.isEmpty, repositories.allSatisfy(GitHubClient.isValidRepository) else {
            throw GitHubFailure("Choose an account and valid repositories before refreshing.")
        }
        if owner != account {
            owner = account
            pages.removeAll()
            earliestPoll = .distantPast
            backoff = 60
        }
        var stale = Set(repositories)
        pages = pages.filter { stale.contains($0.key) }
        var warnings: [String] = []
        do {
            guard earliestPoll <= now() else { throw Failure.paused }
            let profile = try await read(InboxRequest("user"))
            struct User: Decodable { let login: String }
            let viewer: User = try GitHubClient.decode(profile.data)
            guard viewer.login == account else { throw Failure.identity }
            for repository in stale.sorted() {
                do {
                    pages[repository] = try await poll(repository)
                    stale.remove(repository)
                } catch Failure.denied {
                    pages[repository] = nil
                    warnings.append("\(repository) · Check repository permissions.")
                } catch let failure as Failure {
                    throw failure
                } catch {
                    try Task.checkCancellation()
                    warnings.append("\(repository) · Couldn’t refresh open PRs.")
                }
            }
            backoff = 60
        } catch Failure.identity {
            pages.removeAll()
            throw GitHubFailure("Your GitHub sign-in changed. Reconnect before browsing the inbox.")
        } catch Failure.paused {
            warnings.append("GitHub requested a pause. Refresh will resume automatically.")
        } catch {
            try Task.checkCancellation()
            warnings.append("Couldn’t verify your GitHub account. Check your connection and sign-in.")
        }
        try Task.checkCancellation()
        var seen: Set<String> = []
        let pulls = pages.keys.sorted().flatMap { pages[$0, default: []].flatMap(\.pulls) }
            .filter { seen.insert($0.id).inserted }.sorted { $0.updatedAt > $1.updatedAt }
        return InboxSnapshot(pulls: pulls, warnings: warnings, staleRepositories: stale,
                             retryAfter: earliestPoll > now() ? earliestPoll : nil)
    }

    // Replace a repository only when every page succeeds, even when the page count shrinks.
    private func poll(_ repository: String) async throws -> [Page] {
        let previous = pages[repository] ?? []
        var result: [Page] = []
        let size = GitHubClient.pageSize
        let path = "repos/\(repository)/pulls?state=open&sort=updated&per_page=\(size)&page="
        repeat {
            let cached = previous.indices.contains(result.count) ? previous[result.count] : nil
            let reply = try await read(InboxRequest(path + String(result.count + 1), etag: cached?.etag))
            if reply.status == 304 {
                guard let cached, cached.etag != nil else { throw InboxResponse.invalid }
                result.append(cached)
            } else {
                let rows = try GitHubClient.pullPage(reply.data, in: repository)
                result.append(Page(etag: reply.etag, pulls: rows))
            }
        } while result.last?.pulls.count == size
        return result
    }

    private func read(_ request: InboxRequest) async throws -> InboxResponse {
        try Task.checkCancellation()
        let response = try await send(request)
        try Task.checkCancellation()
        if let interval = response.pollInterval { earliestPoll = max(earliestPoll, now().addingTimeInterval(interval)) }
        if response.status == 401 { throw Failure.identity }
        if response.status == 429 || response.retry != nil || response.reset != nil {
            let delay = now().addingTimeInterval(response.retry ?? backoff)
            earliestPoll = max(earliestPoll, response.reset ?? delay)
            backoff = min(900, backoff * 2)
            throw Failure.paused
        }
        if response.status == 403 || response.status == 404 { throw Failure.denied }
        guard response.status == 200 || response.status == 304 else { throw InboxResponse.invalid }
        return response
    }
}
