import Foundation

package struct ReviewReadiness: Sendable {
    package let facts: InboxFacts
    package let checks: [Check]
    package let reviewers: [String]
    package let partial: Bool

    package struct Check: Decodable, Sendable {
        package enum Result: Int, Sendable { case failed, pending, unknown, passed }
        let name, status, conclusion, title, permalink: String?
        let context, state, description: String?
        let annotations: Annotations?
        package let isRequired: Bool?

        package var label: String { name ?? context ?? "Unnamed check" }
        package var result: Result {
            switch conclusion ?? state ?? status {
            case "FAILURE", "ERROR", "TIMED_OUT", "CANCELLED", "ACTION_REQUIRED", "STALE", "STARTUP_FAILURE": .failed
            case "QUEUED", "IN_PROGRESS", "WAITING", "EXPECTED", "PENDING", "REQUESTED": .pending
            case "SUCCESS", "NEUTRAL", "SKIPPED": .passed
            default: .unknown
            }
        }

        package var detail: String? {
            if let note = annotations?.nodes.first, note.annotationLevel == "FAILURE" {
                let whereAt = note.location.map { "\(note.path):\($0.start.line)" } ?? note.path
                return "\(whereAt)\n\(note.message.prefix(900))"
            }
            return (title ?? description).map { String($0.prefix(900)) }
        }

        package func link(for pull: PullRequest) -> URL? {
            if let permalink, let url = URL(string: permalink), url.scheme == "https", url.host == "github.com",
               url.port == nil, url.user == nil, url.password == nil,
               url.path.lowercased().hasPrefix("/\(pull.repository.lowercased())/") { return url }
            return pull.url?.appending(path: "checks")
        }

        struct Annotations: Decodable, Sendable {
            struct Note: Decodable, Sendable {
                struct Location: Decodable, Sendable {
                    struct Position: Decodable, Sendable { let line: Int }
                    let start: Position
                }
                let path, message, annotationLevel: String
                let location: Location?
            }
            let nodes: [Note]
        }
    }

    struct Contexts: Decodable {
        struct Page: Decodable { let hasNextPage: Bool }
        let nodes: [Check?]
        let pageInfo: Page
    }

    struct Requests: Decodable {
        struct Item: Decodable {
            struct Reviewer: Decodable { let login, slug: String? }
            let requestedReviewer: Reviewer?
        }
        let nodes: [Item]
    }

    static func fields(for number: Int) -> String {
        """
        reviewRequests(first:4) { nodes { requestedReviewer { ... on User { login } ... on Team { slug } } } }
        commits(last:1) { nodes { commit { statusCheckRollup {
          contexts(first:40) {
            pageInfo { hasNextPage }
            nodes {
              ... on CheckRun {
                name status conclusion title permalink isRequired(pullRequestNumber:\(number))
                annotations(first:1) { nodes { path message annotationLevel location { start { line } } } }
              }
              ... on StatusContext { context state description isRequired(pullRequestNumber:\(number)) }
            }
          }
        } } } }
        """
    }
}

extension GitHubClient {
    package func readiness(for pull: PullRequest, baseSHA: String, account: String) async throws -> ReviewReadiness {
        let request = try InboxMetadata.request(pull.repository, [pull], inspect: true)
        guard let query = request.query, !account.isEmpty else { throw InboxResponse.invalid }
        try Task.checkCancellation()
        let response = try await graphql(query)
        try Task.checkCancellation()
        guard response.status == 200 else { throw InboxResponse.invalid }
        let reply = try JSONDecoder().decode(InboxMetadata.self, from: response.data)
        guard let data = reply.data, data.viewer.login == account,
              let node = data.repository?["p\(pull.number)"] ?? nil,
              let facts = node.facts(for: pull), facts.baseSHA == baseSHA,
              let tip = node.commits?.nodes.first?.commit, tip.oid == pull.headSHA else {
            throw GitHubFailure.changed
        }
        let reviewers = node.reviewRequests?.nodes.compactMap { item -> String? in
            let reviewer = item.requestedReviewer
            return reviewer?.login ?? reviewer?.slug
        } ?? []
        let page = tip.statusCheckRollup?.contexts
        let checks = (page?.nodes.compactMap { $0 } ?? []).sorted {
            if $0.result != $1.result { return $0.result.rawValue < $1.result.rawValue }
            return $0.isRequired == true && $1.isRequired != true
        }
        let partial = reply.errors?.isEmpty == false || page?.pageInfo.hasNextPage == true ||
            page?.nodes.count != checks.count || checks.contains { $0.result == .unknown || $0.isRequired == nil }
        return ReviewReadiness(facts: facts, checks: checks, reviewers: reviewers, partial: partial)
    }
}
