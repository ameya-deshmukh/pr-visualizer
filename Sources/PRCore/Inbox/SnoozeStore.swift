import Darwin
import Foundation
import SQLite3

package actor SnoozeStore {
    private let directory: URL
    private struct StorageError: LocalizedError {
        var errorDescription: String? { "Couldn’t access local snoozes. Check permissions and disk space." }
    }
    private let failure = StorageError()

    package init() {
        self.init(directory: URL.applicationSupportDirectory.appending(path: "PR Visualizer/Inbox"))
    }

    init(directory: URL) { self.directory = directory }

    package func load(account: String, repositories: [String], now: Date) throws -> [String: Date] {
        try database { db in
            try execute(db, "DELETE FROM snoozes WHERE account = ? AND wake <= ?", [account], time: now)
            var result: [String: Date] = [:]
            for repository in Set(repositories.map { $0.lowercased() }) {
                let query = "SELECT pull || '@' || head, wake FROM snoozes WHERE account = ? AND repository = ?"
                try execute(db, query, [account, repository]) { row in
                    guard let key = sqlite3_column_text(row, 0) else { throw failure }
                    result[String(cString: key)] = Date(timeIntervalSince1970: sqlite3_column_double(row, 1))
                }
            }
            return result
        }
    }

    package func set(_ date: Date?, for pull: PullRequest, account: String) throws {
        try database { db in
            if let date {
                let upsert = """
                    INSERT INTO snoozes(account, pull, repository, head, wake) VALUES(?,?,?,?,?)
                    ON CONFLICT(account, pull) DO UPDATE SET head = excluded.head, wake = excluded.wake
                    """
                try execute(db, upsert, [account, pull.id, pull.repository.lowercased(), pull.headSHA], time: date)
            } else {
                try execute(db, "DELETE FROM snoozes WHERE account = ? AND pull = ?", [account, pull.id])
            }
        }
    }

    private func database<T>(_ work: (OpaquePointer) throws -> T) throws -> T {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard try directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw failure }
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        // Resolve system aliases such as /var before asking SQLite to reject links to the database.
        guard let parent = realpath(directory.deletingLastPathComponent().path, nil) else { throw failure }
        defer { free(parent) }
        let file = String(cString: parent) + "/" + directory.lastPathComponent + "/snoozes.sqlite3"
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOFOLLOW
        let status = sqlite3_open_v2(file, &handle, flags, nil)
        defer { sqlite3_close(handle) }
        guard status == SQLITE_OK, let db = handle, sqlite3_busy_timeout(db, 1_000) == SQLITE_OK else { throw failure }
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file)
        try execute(db, """
            CREATE TABLE IF NOT EXISTS snoozes(
              account TEXT NOT NULL, pull TEXT NOT NULL, repository TEXT NOT NULL, head TEXT NOT NULL,
              wake REAL NOT NULL, PRIMARY KEY(account, pull)
            ) STRICT
            """, [])
        return try work(db)
    }

    private func execute(_ db: OpaquePointer, _ sql: String, _ values: [String], time: Date? = nil,
                         row: (OpaquePointer) throws -> Void = { _ in }) throws {
        var handle: OpaquePointer?
        defer { sqlite3_finalize(handle) }
        guard sqlite3_prepare_v2(db, sql, -1, &handle, nil) == SQLITE_OK, let statement = handle else { throw failure }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (index, value) in values.enumerated() {
            guard !value.isEmpty, !value.contains("\0"),
                  sqlite3_bind_text(statement, Int32(index + 1), value, -1, transient) == SQLITE_OK else { throw failure }
        }
        if let seconds = time?.timeIntervalSince1970 {
            guard seconds.isFinite,
                  sqlite3_bind_double(statement, Int32(values.count + 1), seconds) == SQLITE_OK else { throw failure }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: try row(statement)
            case SQLITE_DONE: return
            default: throw failure
            }
        }
    }
}
