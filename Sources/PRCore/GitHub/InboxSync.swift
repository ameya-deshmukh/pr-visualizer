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
    private var quotaExhausted = false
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
        var facts: [String: InboxFacts] = [:]
        do {
            guard earliestPoll <= now() else { throw Failure.paused }
            quotaExhausted = false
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
            // Check and review activity can change without invalidating the REST list's ETag.
            for repository in pages.keys.sorted() where !stale.contains(repository) {
                let rows = rows(in: repository)
                do {
                    let details = try await metadata(for: rows, repository: repository, account: account)
                    facts.merge(details.facts) { _, new in new }
                    if details.partial || rows.contains(where: { details.facts[$0.id]?.unresolved == nil }) {
                        warnings.append("\(repository) · Some review details are incomplete or changed during refresh.")
                    }
                } catch let failure as Failure where failure != .denied {
                    throw failure
                } catch {
                    try Task.checkCancellation()
                    warnings.append("\(repository) · Couldn’t refresh checks and review threads.")
                }
            }
            backoff = 60
        } catch Failure.identity, Failure.denied {
            pages.removeAll()
            throw GitHubFailure("Your GitHub sign-in changed. Reconnect before browsing the inbox.")
        } catch Failure.paused {
            warnings.append("GitHub requested a pause. Refresh will resume automatically.")
        } catch {
            try Task.checkCancellation()
            warnings.append("Couldn’t verify your GitHub account. Check your connection and sign-in.")
        }
        try Task.checkCancellation()
        let pulls = pages.keys.sorted().flatMap { rows(in: $0) }.sorted { $0.updatedAt > $1.updatedAt }
        return InboxSnapshot(pulls: pulls, facts: facts, warnings: warnings, staleRepositories: stale,
                             retryAfter: earliestPoll > now() ? earliestPoll : nil)
    }

    private func rows(in repository: String) -> [PullRequest] {
        var seen: Set<String> = []
        return pages[repository, default: []].flatMap(\.pulls).filter { seen.insert($0.id).inserted }
    }

    private func metadata(for rows: [PullRequest], repository: String,
                          account: String) async throws -> (facts: [String: InboxFacts], partial: Bool) {
        var result: [String: InboxFacts] = [:]
        var partial = false
        for offset in stride(from: 0, to: rows.count, by: 50) {
            let batch = rows[offset...].prefix(50)
            let response = try await read(InboxMetadata.request(repository, batch))
            let payload: InboxMetadata = try GitHubClient.decode(response.data)
            if payload.errors?.contains(where: { $0.type == "RATE_LIMITED" }) == true { throw pause() }
            if payload.errors?.isEmpty == false { partial = true }
            guard let data = payload.data else { throw InboxResponse.invalid }
            guard data.viewer.login == account else { throw Failure.identity }
            guard let nodes = data.repository else { throw InboxResponse.invalid }
            for pull in batch {
                if let node = nodes["p\(pull.number)"] ?? nil { result[pull.id] = node.facts(for: pull) }
            }
        }
        return (result, partial)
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
        guard !quotaExhausted else { throw Failure.paused }
        let response = try await send(request)
        try Task.checkCancellation()
        if let interval = response.pollInterval { earliestPoll = max(earliestPoll, now().addingTimeInterval(interval)) }
        if response.status == 401 { throw Failure.identity }
        if response.status == 429 || response.retry != nil || (response.status >= 400 && response.reset != nil) ||
            (response.status == 403 && String(decoding: response.data.prefix(512), as: UTF8.self)
                .localizedCaseInsensitiveContains("rate limit")) {
            throw pause(response)
        }
        if response.status == 403 || response.status == 404 { throw Failure.denied }
        guard response.status == 200 || response.status == 304 else { throw InboxResponse.invalid }
        if let reset = response.reset {
            earliestPoll = max(earliestPoll, reset)
            quotaExhausted = true
        }
        return response
    }

    private func pause(_ response: InboxResponse? = nil) -> Failure {
        let seconds = response?.retry ?? (response?.reset == nil ? backoff : 0)
        let deadline = max(response?.reset ?? .distantPast, now().addingTimeInterval(seconds))
        earliestPoll = max(earliestPoll, deadline)
        backoff = min(900, backoff * 2)
        return .paused
    }
}
