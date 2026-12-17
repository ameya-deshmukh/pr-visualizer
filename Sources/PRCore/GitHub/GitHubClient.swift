import Foundation

public enum GitHubSource: String, Sendable {
    case cli, token
}

struct GitHubFailure: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

/// GitHub.com transport. Repository discovery never triggers a pull or file fetch.
public struct GitHubClient: Sendable {
    static let pageSize = 100
    private let get: @Sendable (String) async throws -> Data

    typealias Put = @Sendable (String, [String: String]) async throws -> Data
    let put: Put
    typealias GraphQL = @Sendable (Data) async throws -> InboxResponse
    let graphql: GraphQL

    public init(source: GitHubSource) {
        let graphql: GraphQL = { try await InboxRequest(query: $0).send(using: source) }
        switch source {
        case .cli:
            self.init(get: { try await GitHubCLI.request($0) },
                      put: { try await GitHubCLI.request($0, put: $1) }, graphql: graphql)
        case .token:
            self.init(get: { try await GitHubToken.request($0, token: GitHubToken.read()) },
                      put: { try await GitHubToken.request($0, token: GitHubToken.read(), put: $1) }, graphql: graphql)
        }
    }

    init(get: @escaping @Sendable (String) async throws -> Data,
         put: @escaping Put = { _, _ in throw GitHubFailure("Read-only connection.") },
         graphql: @escaping GraphQL = { _ in throw GitHubFailure("Read-only connection.") }) {
        self.get = get
        self.put = put
        self.graphql = graphql
    }

    public static func isValidRepository(_ repository: String) -> Bool {
        repository.wholeMatch(of: /[a-zA-Z0-9][a-zA-Z0-9_-]*\/[a-zA-Z0-9_.-]+/) != nil
            && !repository.hasSuffix("/.") && !repository.hasSuffix("/..")
    }

    public func login() async throws -> String {
        try await profile().login
    }

    public func profile() async throws -> (login: String, avatarURL: URL?) {
        let user: User = try await decode("user")
        return (user.login, user.thumbnailURL)
    }

    public func repositories(page: Int) async throws -> (names: [String], nextPage: Int?) {
        guard page > 0 else { throw GitHubFailure("Invalid page number.") }
        let repos: [Repository] = try await decodePage("user/repos?sort=pushed", page)
        return (repos.map(\.fullName), repos.count == Self.pageSize ? page + 1 : nil)
    }

    public func openPulls(in repository: String) async throws -> [PullRequest] {
        guard Self.isValidRepository(repository) else { throw GitHubFailure("Use an owner/repository name.") }
        var pulls: [PullRequest] = []
        var seen: Set<Int> = []
        try await each("repos/\(repository)/pulls?state=open&sort=updated") { (pr: Pull) in
            guard seen.insert(pr.number).inserted else { return }
            pulls.append(pr.value(in: repository))
        }
        return pulls
    }

    /// Read names from the default branch, without requesting any file contents.
    public func repositoryMap(for repository: String) async throws -> RepositoryMap {
        guard Self.isValidRepository(repository) else { throw GitHubFailure("Invalid repository.") }
        struct Tree: Decodable {
            struct Entry: Decodable { let path, type: String }
            let truncated: Bool
            let tree: [Entry]
        }
        let tree: Tree = try await decode("repos/\(repository)/git/trees/HEAD?recursive=1")
        let paths = tree.tree.compactMap { $0.type == "blob" ? $0.path : nil }
        try Task.checkCancellation()
        return RepositoryMap.build(paths: paths, origin: tree.truncated ? .partialTree : .repository)
    }

    /// Keep paging serial within a repository. Limit concurrent gh processes and preserve
    /// repository order for error messages and PRs with equal timestamps.
    package func openPulls(in repositories: [String]) async throws -> (pulls: [PullRequest], errors: [String]) {
        typealias Batch = (index: Int, pulls: [PullRequest], error: String?)
        return try await withThrowingTaskGroup(of: Batch.self) { group in
            var batches: [Batch] = []
            for (index, repository) in repositories.enumerated() {
                if index >= 3, let batch = try await group.next() { batches.append(batch) }
                try Task.checkCancellation()
                group.addTask {
                    do { return (index, try await openPulls(in: repository), nil) }
                    catch {
                        try Task.checkCancellation()
                        return (index, [], "\(repository) · \(error.localizedDescription)")
                    }
                }
            }
            for try await batch in group { batches.append(batch) }
            batches.sort { $0.index < $1.index }
            let pulls = batches.flatMap(\.pulls).sorted { $0.updatedAt > $1.updatedAt }
            return (pulls, batches.compactMap(\.error))
        }
    }

    public func files(for pull: PullRequest) async throws -> [ChangedFile] {
        try await review(for: pull).files
    }

    package func review(for pull: PullRequest) async throws -> (files: [ChangedFile], target: MergeTarget?) {
        guard Self.isValidRepository(pull.repository), pull.number > 0 else {
            throw GitHubFailure("Invalid pull request.")
        }
        let endpoint = "repos/\(pull.repository)/pulls/\(pull.number)"
        var files: [ChangedFile] = []
        var budget = PatchLimits.perPull
        // GitHub exposes at most 3,000 files. Reduce patch data before fetching the next page.
        try await each("\(endpoint)/files", maxPages: 3_000 / Self.pageSize) { (file: FileChange) in
            var patch = file.patch
            let limit = min(budget, PatchLimits.perFile)
            if limit < 32 {
                patch = nil
            } else if let text = patch, text.utf8.count > limit {
                patch = text.utf8Prefix(limit - 32) + "\n[patch truncated]"
            }
            budget -= patch?.utf8.count ?? 0
            files.append(ChangedFile(
                path: file.filename, status: file.status, additions: file.additions,
                deletions: file.deletions, patch: patch
            ))
        }
        // A force-push during pagination could otherwise mix revisions in a single visualization.
        let latest: PullRevision = try await decode(endpoint)
        guard latest.head.sha == pull.headSHA, Set(files.map(\.path)).count == files.count else {
            throw GitHubFailure("This pull request changed. Refresh the list and try again.")
        }
        return (files, latest.target(for: pull))
    }

    private func each<Item: Decodable>(
        _ path: String, maxPages: Int = .max, consume: (Item) -> Void
    ) async throws {
        for page in 1...maxPages {
            let rows: [Item] = try await decodePage(path, page)
            rows.forEach(consume)
            if rows.count < Self.pageSize { break }
        }
    }

    private func decodePage<Item: Decodable>(_ path: String, _ page: Int) async throws -> [Item] {
        let separator = path.contains("?") ? "&" : "?"
        return try await decode("\(path)\(separator)per_page=\(Self.pageSize)&page=\(page)")
    }

    func decode<Value: Decodable>(_ path: String) async throws -> Value {
        try Task.checkCancellation()
        let data = try await get(path)
        try Task.checkCancellation()
        return try Self.decode(data)
    }

    static func decode<Value: Decodable>(_ data: Data) throws -> Value {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .iso8601
        do { return try decoder.decode(Value.self, from: data) }
        catch { throw GitHubFailure("GitHub returned an unexpected response. Try refreshing.") }
    }

    static func pullPage(_ data: Data, in repository: String) throws -> [PullRequest] {
        let rows: [Pull] = try decode(data)
        return rows.map { $0.value(in: repository) }
    }
}

private struct User: Decodable {
    let login: String
    let avatarUrl: String?

    var thumbnailURL: URL? {
        guard let avatarUrl, let url = URL(string: avatarUrl),
              url.scheme == "https", url.host == "avatars.githubusercontent.com",
              url.user == nil, url.password == nil, url.port == nil else { return nil }
        return url.appending(queryItems: [URLQueryItem(name: "s", value: "64")])
    }
}

private struct Repository: Decodable { let fullName: String }
private struct Head: Decodable { let ref, sha: String }
private struct Base: Decodable { let ref: String }

private struct Pull: Decodable {
    let number: Int
    let title: String
    let user: User?
    let base: Base
    let head: Head
    let updatedAt: Date
    let draft: Bool?
    let body: String?

    func value(in repository: String) -> PullRequest {
        PullRequest(repository: repository, number: number, title: title, author: user?.login ?? "ghost",
                    base: base.ref, head: head.ref, headSHA: head.sha, updatedAt: updatedAt,
                    isDraft: draft ?? false, body: body ?? "")
    }
}

private struct FileChange: Decodable {
    let filename, status: String
    let additions, deletions: Int
    let patch: String?
}
