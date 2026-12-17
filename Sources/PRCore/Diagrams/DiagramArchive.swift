import CryptoKit
import Foundation
import ImageIO
import SQLite3

package struct DiagramScope: Hashable, Sendable {
    package let repository: String
    package let number: Int
    fileprivate let key: Data

    package init(account: String, repository: String, number: Int) {
        self.repository = repository
        self.number = number
        key = Data(SHA256.hash(data: Data("\(account.lowercased())\0\(repository.lowercased())".utf8)))
    }

    package var preference: String { "saveDiagrams.\(key.base64EncodedString()).\(number)" }
}

package struct DiagramSnapshot: Codable, Identifiable, Sendable {
    package enum Kind: String, Codable, Sendable { case review, overview, details, example }
    package let id: String
    package let date: Date
    package let revision: String
    package let style: VisualMode
    package let thread: UUID?
    package let kind: Kind
}

package actor DiagramArchive {
    package static let shared = DiagramArchive(directory: .applicationSupportDirectory.appending(path: "PR Visualizer/Diagrams"))
    package static let countLimit = 60
    package static let sizeLimitMiB = 128
    private static let byteLimit = sizeLimitMiB * 1024 * 1024
    private let directory: URL
    init(directory: URL) { self.directory = directory }

    package enum Failure: LocalizedError {
        case database, image, full
        package var errorDescription: String? {
            switch self {
            case .database: "Couldn’t open diagram history. Check available space and Application Support permissions."
            case .image: "Couldn’t read the diagram image. Try saving a new snapshot."
            case .full: "This PR’s diagram history is full. Delete an older snapshot to make space."
            }
        }
    }

    package func pulls(account: String, repositories: [String]) throws -> [DiagramScope] {
        let db = try Database(directory)
        var scopes: [DiagramScope] = []
        for repo in repositories {
            let key = DiagramScope(account: account, repository: repo, number: 0).key
            try db.run("SELECT DISTINCT pr FROM diagrams WHERE repo = ? ORDER BY pr DESC", [key]) { row in
                scopes.append(DiagramScope(account: account, repository: repo, number: Int(sqlite3_column_int64(row, 0))))
            }
        }
        return scopes
    }

    package func list(_ scope: DiagramScope) throws -> [DiagramSnapshot] {
        var items: [DiagramSnapshot] = []
        let sql = "SELECT info FROM diagrams WHERE repo = ? AND pr = \(scope.number) ORDER BY saved DESC, rowid DESC"
        try Database(directory).run(sql, [scope.key]) { row in
            items.append(try JSONDecoder().decode(DiagramSnapshot.self, from: Database.data(row)))
        }
        return items
    }

    package func image(_ id: String, in scope: DiagramScope) throws -> CGImage {
        var image: CGImage?
        let sql = "SELECT png FROM diagrams WHERE repo = ? AND pr = \(scope.number) AND id = ?"
        try Database(directory).run(sql, [scope.key, Data(id.utf8)]) { row in
            guard let source = CGImageSourceCreateWithData(try Database.data(row) as CFData, nil),
                  CGImageSourceGetType(source) as String? == "public.png",
                  let attributes = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = attributes[kCGImagePropertyPixelWidth] as? Int,
                  let height = attributes[kCGImagePropertyPixelHeight] as? Int,
                  Self.fits(width, height) else { throw Failure.image }
            image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        }
        guard let image else { throw Failure.image }
        return image
    }

    package func delete(_ id: String, in scope: DiagramScope) throws {
        let sql = "DELETE FROM diagrams WHERE repo = ? AND pr = \(scope.number) AND id = ?"
        try Database(directory).run(sql, [scope.key, Data(id.utf8)])
    }

    private static func fits(_ width: Int, _ height: Int) -> Bool {
        width > 0 && height > 0 && width <= 20_000_000 / height
    }

    package func save(_ image: CGImage, in scope: DiagramScope, revision: String, style: VisualMode,
                      thread: UUID? = nil, kind: DiagramSnapshot.Kind = .review) throws -> String {
        let bytes = NSMutableData()
        guard Self.fits(image.width, image.height),
              let output = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil) else { throw Failure.image }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output), bytes.length <= 16 * 1024 * 1024 else { throw Failure.image }
        let png = bytes as Data
        var hash = SHA256()
        hash.update(data: Data("\(revision)|\(style.rawValue)|\(thread?.uuidString ?? "")|\(kind.rawValue)".utf8))
        hash.update(data: png)
        let id = Data(hash.finalize()).base64EncodedString()
        let entry = DiagramSnapshot(id: id, date: .now, revision: revision, style: style, thread: thread, kind: kind)
        try Task.checkCancellation()
        let db = try Database(directory)
        try db.run("BEGIN IMMEDIATE")
        let existing = try db.first("SELECT 1 FROM diagrams WHERE repo = ? AND pr = \(scope.number) AND id = ?",
                                    [scope.key, Data(id.utf8)])
        if !existing {
            let quota = """
                SELECT 1 FROM diagrams WHERE repo = ? AND pr = \(scope.number)
                GROUP BY pr HAVING count(*) >= \(Self.countLimit) OR sum(length(png)) + \(png.count) > \(Self.byteLimit)
                """
            guard try !db.first(quota, [scope.key]) else { throw Failure.full }
            let insert = "INSERT INTO diagrams VALUES (?,\(scope.number),?,\(entry.date.timeIntervalSince1970),?,?)"
            try db.run(insert, [scope.key, Data(id.utf8), try JSONEncoder().encode(entry), png])
        }
        try db.run("COMMIT")
        return id
    }
}

private final class Database {
    private let db: OpaquePointer
    private let failure = DiagramArchive.Failure.database

    init(_ directory: URL) throws {
        let files = FileManager.default
        try files.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard try directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else { throw failure }
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        guard let parent = realpath(directory.deletingLastPathComponent().path, nil) else { throw failure }
        defer { free(parent) }
        let path = String(cString: parent) + "/" + directory.lastPathComponent + "/history.sqlite"
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw failure
        }
        db = handle
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        sqlite3_busy_timeout(db, 1_000)
        try run("PRAGMA secure_delete = ON")
        try run("""
            CREATE TABLE IF NOT EXISTS diagrams(
              repo BLOB NOT NULL, pr INTEGER NOT NULL, id BLOB NOT NULL, saved REAL NOT NULL, info BLOB NOT NULL,
              png BLOB NOT NULL, PRIMARY KEY(repo, pr, id))
            """)
        try run("CREATE INDEX IF NOT EXISTS timeline ON diagrams(repo, pr, saved)")
    }

    deinit { sqlite3_close(db) }

    static func data(_ row: OpaquePointer) throws -> Data {
        guard let bytes = sqlite3_column_blob(row, 0) else { throw DiagramArchive.Failure.database }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(row, 0)))
    }

    func first(_ sql: String, _ args: [Data]) throws -> Bool {
        var found = false
        try run(sql, args) { _ in found = true }
        return found
    }

    func run(_ sql: String, _ args: [Data] = [], row: (OpaquePointer) throws -> Void = { _ in }) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw failure }
        defer { sqlite3_finalize(statement) }
        for (i, bytes) in args.enumerated() {
            let status = bytes.withUnsafeBytes {
                sqlite3_bind_blob(statement, Int32(i + 1), $0.baseAddress, Int32($0.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            }
            guard status == SQLITE_OK else { throw failure }
        }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_DONE: return
            case SQLITE_ROW: try row(statement)
            default: throw failure
            }
        }
    }
}
