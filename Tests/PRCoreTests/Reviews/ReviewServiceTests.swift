import Foundation
import Testing
@testable import PRCore

private actor SimulatedReviews {
    private var published = false
    private(set) var posts = 0
    let fixture = ReviewFixture()

    nonisolated func service(_ root: URL) -> ReviewService {
        ReviewService(github: GitHubClient { try await self.get($0) }, directory: root) { path, body in
            try await self.post(path, body)
        }
    }

    private func get(_ path: String) throws -> Data {
        switch path {
        case "user": return Data(#"{"login":"owner"}"#.utf8)
        case fixture.path: return Data(fixture.revision.utf8)
        case fixture.path + "/reviews?per_page=100&page=1":
            return Data((published ? "[\(fixture.receipt)]" : "[]").utf8)
        default: throw GitHubFailure("Unexpected read")
        }
    }

    private func post(_ path: String, _ payload: [String: String]) throws -> Data {
        #expect(path == fixture.path + "/reviews")
        #expect(payload == fixture.draft().payload)
        posts += 1
        published = true
        throw URLError(.networkConnectionLost)
    }
}

struct ReviewServiceTests {
    @Test func lostReplyRecoversOneReviewAndBlocksResubmission() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let server = SimulatedReviews()
        let service = server.service(root)
        let draft = ReviewFixture().draft()
        let record = try await service.submit(draft)
        #expect(record.reviewID == 42 && !record.deliveryIssue)
        await #expect(throws: GitHubFailure.self) { try await service.submit(draft) }
        #expect(await server.posts == 1)
    }
}
