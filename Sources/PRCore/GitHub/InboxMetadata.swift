import Foundation

struct InboxMetadata: Decodable {
    struct Viewer: Decodable { let login: String }
    struct Problem: Decodable { let type: String? }
    struct Result: Decodable {
        let viewer: Viewer
        let repository: [String: Node?]?
    }
    let data: Result?
    let errors: [Problem]?

    static func request(_ repository: String, _ pulls: ArraySlice<PullRequest>, inspect: Bool = false) throws -> InboxRequest {
        guard GitHubClient.isValidRepository(repository), pulls.allSatisfy({ $0.number > 0 }) else {
            throw InboxResponse.invalid
        }
        let parts = repository.split(separator: "/")
        let fields = pulls.map { "p\($0.number):pullRequest(number:\($0.number)){ ...details }" }
        let detail = inspect && pulls.count == 1 ? pulls.first.map { ReviewReadiness.fields(for: $0.number) } : nil
        let query = """
        query {
          viewer { login }
          repository(owner:"\(parts[0])", name:"\(parts[1])") { \(fields.joined(separator: " ")) }
        }
        fragment details on PullRequest {
          number repository { nameWithOwner } state isDraft headRefName headRefOid baseRefName baseRefOid
          reviewDecision mergeStateStatus additions deletions changedFiles
          commits(last:1) { nodes { commit { oid statusCheckRollup { state } } } }
          reviewThreads(first:100) { nodes { isResolved isOutdated } pageInfo { hasNextPage } }
          \(detail ?? "")
        }
        """
        return InboxRequest(query: try JSONEncoder().encode(["query": query]))
    }

    struct Node: Decodable {
        struct Repository: Decodable { let nameWithOwner: String }
        struct Commits: Decodable {
            struct Item: Decodable {
                struct Commit: Decodable {
                    struct Rollup: Decodable {
                        let state: String
                        let contexts: ReviewReadiness.Contexts?
                    }
                    let oid: String
                    let statusCheckRollup: Rollup?
                }
                let commit: Commit
            }
            let nodes: [Item]
        }
        struct Threads: Decodable {
            struct Thread: Decodable { let isResolved, isOutdated: Bool }
            struct Page: Decodable { let hasNextPage: Bool }
            let pageInfo: Page
            let nodes: [Thread]
        }
        let number: Int
        let repository: Repository
        let state, headRefName, headRefOid, baseRefName, baseRefOid: String
        let isDraft: Bool
        let reviewDecision, mergeStateStatus: String?
        let additions, deletions, changedFiles: Int
        let commits: Commits?
        let reviewThreads: Threads?
        let reviewRequests: ReviewReadiness.Requests?

        func facts(for pull: PullRequest) -> InboxFacts? {
            guard repository.nameWithOwner.lowercased() == pull.repository.lowercased(), number == pull.number,
                  state == "OPEN", isDraft == pull.isDraft, headRefName == pull.head, baseRefName == pull.base,
                  headRefOid == pull.headSHA, baseRefOid.wholeMatch(of: /[0-9a-f]{40}/) != nil else { return nil }
            let tip = commits?.nodes.first?.commit
            let unresolved = reviewThreads.flatMap { page in
                page.pageInfo.hasNextPage ? nil : page.nodes.filter { !$0.isResolved && !$0.isOutdated }.count
            }
            return InboxFacts(baseSHA: baseRefOid, checks: tip?.oid == headRefOid ? tip?.statusCheckRollup?.state : nil,
                              decision: reviewDecision, unresolved: unresolved, additions: additions,
                              deletions: deletions, fileCount: changedFiles, mergeState: mergeStateStatus)
        }
    }
}
