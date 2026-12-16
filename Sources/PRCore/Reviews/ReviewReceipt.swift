import Foundation

private struct ReviewReceipt: Decodable {
    struct User: Decodable { let login: String }
    let id: Int
    let user: User?
    let body, commitId, state: String?
}

extension ReviewTransaction {
    var path: String { "repos/\(record.repository)/pulls/\(record.number)/reviews" }

    private func matches(_ review: ReviewReceipt) -> Bool {
        let expected = switch event {
        case "APPROVE": "APPROVED"
        case "REQUEST_CHANGES": "CHANGES_REQUESTED"
        default: "COMMENTED"
        }
        return review.id > 0 && review.user?.login.lowercased() == record.account.lowercased() &&
            review.commitId == record.headSHA && review.state == expected && review.body.map(Self.hash) == digest
    }

    func receiptID(_ data: Data) throws -> Int {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let review = try decoder.decode(ReviewReceipt.self, from: data)
        guard matches(review) else { throw UnconfirmedWrite() }
        return review.id
    }

    // Check before submitting so reconciliation can never mistake an older identical comment for this one.
    func findReceipt(using github: GitHubClient) async throws -> Int? {
        guard GitHubClient.isValidRepository(record.repository), record.number > 0,
              try await github.login().lowercased() == record.account.lowercased() else {
            throw GitHubFailure("Check the repository and connected GitHub account before reviewing.")
        }
        var match: Int?
        var page = 1
        while true {
            let reviews: [ReviewReceipt] = try await github.decode("\(path)?per_page=100&page=\(page)")
            for review in reviews where matches(review) {
                guard match == nil || match == review.id else {
                    throw GitHubFailure("Several matching reviews exist. Verify the result on GitHub.")
                }
                match = review.id
            }
            if reviews.count < 100 { return match }
            page += 1
        }
    }
}
