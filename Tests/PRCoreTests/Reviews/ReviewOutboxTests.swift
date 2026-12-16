import Foundation
import Testing
@testable import PRCore

struct ReviewOutboxTests {
    @Test func confirmedReviewIsDeliveredPrivatelyOnceAndRetiredOnAcknowledgement() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? files.removeItem(at: root) }
        let journal = try ReviewJournal(directory: root)
        let outbox = ReviewOutbox(directory: root)
        let draft = ReviewFixture().draft(.changes, note: "private test note", reason: .bug)
        #expect(try outbox.routing(for: draft) == nil)
        let routes = root.appending(path: "routes/owner/team/app")
        try files.createDirectory(at: routes, withIntermediateDirectories: true)
        let routing = Data(#"{"missionID":"m1","missionName":"Calendar","runID":"r1","route":"worker"}"#.utf8)
        try routing.write(to: routes.appending(path: "4-incorrectSHA.json"))
        #expect(try outbox.routing(for: draft) == nil)
        let route = routes.appending(path: "4-\(draft.pull.headSHA).json")
        try Data("invalid".utf8).write(to: route)
        #expect(throws: GitHubFailure.self) { try outbox.routing(for: draft) }
        try routing.write(to: route)
        let transaction = try ReviewTransaction(draft, routing: outbox.routing(for: draft))
        try journal.begin(transaction)
        let event = root.appending(path: "outbox/42.json")
        #expect(outbox.deliver(transaction.record).reviewID == nil)
        #expect(!files.fileExists(atPath: event.path))

        let receipt = try journal.confirm(transaction, reviewID: 42)
        let blocked = root.appending(path: "outbox")
        try Data().write(to: blocked)
        #expect(outbox.deliver(receipt).deliveryIssue)
        try files.removeItem(at: blocked)
        #expect(!outbox.deliver(receipt).deliveryIssue)
        let payload = try Data(contentsOf: event)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let record = try decoder.decode(ReviewRecord.self, from: payload)
        #expect(record.routing?.runID == "r1" && record.routing?.missionName == "Calendar")
        #expect(record.version == 1 && record.reason == .bug && record.reviewID == 42)
        #expect(payload.range(of: Data("private test note".utf8)) == nil)
        #expect(try files.attributesOfItem(atPath: event.path)[.posixPermissions] as? Int == 0o600)
        #expect(!outbox.deliver(receipt).deliveryIssue)
        #expect(try files.contentsOfDirectory(atPath: blocked.path) == ["42.json"])
        try Data().write(to: root.appending(path: "ack/42"))
        for _ in 1...2 { #expect(!outbox.deliver(receipt).deliveryIssue) }
        #expect(!files.fileExists(atPath: event.path))
    }
}
