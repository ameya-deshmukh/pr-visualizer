import CryptoKit
import Foundation
import SQLite3

package struct ReviewRouting: Codable, Sendable {
    package let missionID, missionName, runID, route: String?
}

package struct ReviewRecord: Codable, Identifiable, Sendable {
    package let id: UUID
    package let version: Int
    package let account, repository: String
    package let number: Int
    package let headSHA: String
    package let verdict: ReviewVerdict
    package let reason: ReviewReason?
    package let agent: String?
    package let routing: ReviewRouting?
    package let date: Date
    package internal(set) var reviewID: Int?
    package internal(set) var deliveryIssue = false
    package var pullID: String { "\(repository.lowercased())#\(number)" }
    var key: String { "\(account.lowercased())|\(pullID)|\(headSHA)" }
}

struct ReviewTransaction: Codable, Sendable {
    let event: String
    let digest: Data
    var record: ReviewRecord

    init(_ draft: ReviewDraft, routing: ReviewRouting? = nil) {
        event = draft.event
        digest = Self.hash(draft.body)
        record = ReviewRecord(id: UUID(), version: 1, account: draft.account, repository: draft.pull.repository,
                              number: draft.pull.number, headSHA: draft.pull.headSHA, verdict: draft.verdict,
                              reason: draft.reason, agent: draft.agent, routing: routing, date: .now)
    }

    static func hash(_ body: String) -> Data {
        Data(SHA256.hash(data: Data(body.replacingOccurrences(of: "\r\n", with: "\n").utf8)))
    }

    func encoded() throws -> String { String(decoding: try JSONEncoder().encode(self), as: UTF8.self) }
}

// Owned by ReviewService. A unique pending key protects a revision across processes and restarts.
final class ReviewJournal {
    private let db: OpaquePointer
    private static let failure = GitHubFailure("Couldn’t update the private review journal. Check Application Support.")

    init(directory: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard try files.attributesOfItem(atPath: directory.path)[.type] as? FileAttributeType == .typeDirectory,
              let real = realpath(directory.path, nil) else { throw Self.failure }
        defer { free(real) }
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let path = String(cString: real) + "/reviews.sqlite"
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw Self.failure
        }
        db = handle
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        try run("""
        CREATE TABLE IF NOT EXISTS reviews(
            id TEXT PRIMARY KEY, account TEXT NOT NULL, pending TEXT UNIQUE, receipt TEXT UNIQUE, entry TEXT NOT NULL)
        """)
    }

    deinit { sqlite3_close(db) }

    func begin(_ transaction: ReviewTransaction) throws {
        let record = transaction.record
        try run("INSERT INTO reviews (id,account,pending,entry) VALUES(?,?,?,?)",
                [record.id.uuidString, record.account.lowercased(), record.key, try transaction.encoded()])
    }

    func confirm(_ transaction: ReviewTransaction, reviewID: Int) throws -> ReviewRecord {
        var complete = transaction
        complete.record.reviewID = reviewID
        try run("UPDATE reviews SET pending=NULL,receipt=?,entry=? WHERE id=? AND pending IS NOT NULL",
                [String(reviewID), try complete.encoded(), complete.record.id.uuidString])
        guard sqlite3_changes(db) == 1 else { throw Self.failure }
        return complete.record
    }

    func discard(_ record: ReviewRecord) throws {
        try run("DELETE FROM reviews WHERE id=? AND pending IS NOT NULL", [record.id.uuidString])
        guard sqlite3_changes(db) == 1 else {
            throw GitHubFailure("This review changed. Refresh activity before clearing it.")
        }
    }

    func entries(account: String, repositories: [String]) throws -> [ReviewTransaction] {
        let selected = Set(repositories.map { $0.lowercased() })
        return try run("SELECT entry FROM reviews WHERE account=? ORDER BY rowid DESC", [account.lowercased()])
            .filter { selected.contains($0.record.repository.lowercased()) }
    }

    @discardableResult
    private func run(_ sql: String, _ args: [String] = []) throws -> [ReviewTransaction] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { throw Self.failure }
        defer { sqlite3_finalize(statement) }
        for (index, argument) in args.enumerated() {
            let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            guard sqlite3_bind_text(statement, Int32(index + 1), argument, -1, copy) == SQLITE_OK else { throw Self.failure }
        }
        var entries: [ReviewTransaction] = []
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_DONE: return entries
            case SQLITE_ROW:
                guard let text = sqlite3_column_text(statement, 0) else { throw Self.failure }
                let data = Data(bytes: text, count: Int(sqlite3_column_bytes(statement, 0)))
                entries.append(try JSONDecoder().decode(ReviewTransaction.self, from: data))
            default: throw Self.failure
            }
        }
    }
}
