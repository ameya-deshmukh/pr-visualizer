import Foundation
import Testing
@testable import PRCore

private actor SimulatedReviews {
    enum Response { case lost, blocked, rejected, unavailable, accepted }
    var response: Response
    private var gate: CheckedContinuation<Void, Never>?
    private(set) var reads = 0
    private var published = false
    private(set) var posts = 0
    let fixture = ReviewFixture()

    init(_ response: Response = .lost) { self.response = response }
    func unblock() { gate?.resume(); gate = nil }
    func allow() { response = .accepted }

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
            reads += 1
            return Data((published ? "[\(fixture.receipt)]" : "[]").utf8)
        default: throw GitHubFailure("Unexpected read")
        }
    }

    private func post(_ path: String, _ payload: [String: String]) async throws -> Data {
        #expect(path == fixture.path + "/reviews")
        #expect(payload == fixture.draft().payload)
        posts += 1
        if response == .rejected { throw GitHubFailure("Rejected") }
        if response == .unavailable { throw URLError(.timedOut) }
        if response == .blocked { await withCheckedContinuation { gate = $0 } }
        published = true
        if response == .accepted || response == .blocked { return Data(fixture.receipt.utf8) }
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

    @Test func cancellationAfterDispatchCanOnlyBeRecoveredByReading() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let server = SimulatedReviews(.blocked)
        let service = server.service(root)
        let draft = ReviewFixture().draft()
        let submit = Task { try await service.submit(draft) }
        for _ in 0..<200 {
            if await server.posts == 1 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(await server.posts == 1)
        let inFlight = try await service.reconcile(account: "owner", repositories: ["team/app"])
        #expect(inFlight.isEmpty)
        await #expect(throws: GitHubFailure.self) { try await service.submit(draft) }
        #expect(await server.reads == 1)
        submit.cancel()
        await server.unblock()
        let pending = try await submit.value
        #expect(pending.reviewID == nil)
        #expect(!FileManager.default.fileExists(atPath: root.appending(path: "outbox/42.json").path))
        let reopened = server.service(root)
        let records = try await reopened.reconcile(account: "owner", repositories: ["team/app"])
        #expect(records.map(\.reviewID) == [42] && records.first?.id == pending.id)
        #expect(await server.posts == 1)
    }

    @Test func rejectedOrHumanClearedReviewsRequireANewConfirmation() async throws {
        for mode in [SimulatedReviews.Response.rejected, .unavailable] {
            let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            let server = SimulatedReviews(mode)
            let service = server.service(root)
            let draft = ReviewFixture().draft()
            if mode == .rejected {
                await #expect(throws: GitHubFailure.self) { try await service.submit(draft) }
            } else {
                let pending = try await service.submit(draft)
                #expect(pending.reviewID == nil)
                await #expect(throws: GitHubFailure.self) { try await service.submit(draft) }
                try await service.dismissUnconfirmed(pending)
            }
            #expect(await server.posts == 1)
            await server.allow()
            let record = try await service.submit(draft)
            #expect(record.reviewID == 42)
            #expect(await server.posts == 2)
        }
    }

    @Test func privateRoutingIsAvailableBeforeWritingANote() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let server = SimulatedReviews()
        let directory = root.appending(path: "routes/owner/team/app")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let draft = ReviewFixture().draft(.changes)
        try Data(#"{"missionName":"Calendar"}"#.utf8).write(to: directory.appending(path: "4-\(draft.pull.headSHA).json"))
        let routing = try await server.service(root).routing(for: draft)
        #expect(routing?.missionName == "Calendar")
        #expect(await server.reads == 0)
    }
}
