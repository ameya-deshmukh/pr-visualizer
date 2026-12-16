import Foundation
import Testing
@testable import PRCore

struct SnoozeStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    private func pull(_ head: String, repo: String = "Org/App") -> PullRequest {
        PullRequest(repository: repo, number: 17, title: "Not persisted", author: "dev", base: "main",
                    head: "work", headSHA: head, updatedAt: now, isDraft: false)
    }

    @Test func snoozesSurviveRelaunchWithoutHidingANewHeadOrAnUnselectedRepository() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SnoozeStore(directory: folder)
        let wake = now.addingTimeInterval(3600)
        try await store.set(wake, for: pull("v1"), account: "me")
        try await store.set(wake, for: pull("v1", repo: "org/other"), account: "me")
        try await store.set(wake, for: pull("v3"), account: "someone")

        let reopened = SnoozeStore(directory: folder)
        let active = try await reopened.load(account: "me", repositories: ["org/app"], now: now)
        #expect(active == ["org/app#17@v1": wake])
        let later = wake.addingTimeInterval(60)
        try await reopened.set(later, for: pull("v2"), account: "me")
        #expect(try await store.load(account: "me", repositories: ["Org/App"], now: now) == ["org/app#17@v2": later])
        try await store.set(nil, for: pull("v2"), account: "me")
        #expect(try await reopened.load(account: "me", repositories: ["org/app"], now: now).isEmpty)
        #expect(try await reopened.load(account: "someone", repositories: ["org/app"], now: now) == ["org/app#17@v3": wake])
    }

    @Test func expiryPurgesTheRecordAndStorageIsPrivate() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SnoozeStore(directory: folder)
        try await store.set(now, for: pull("v1"), account: "me")
        #expect(try await store.load(account: "me", repositories: ["org/app"], now: now).isEmpty)
        let before = now.addingTimeInterval(-60)
        #expect(try await store.load(account: "me", repositories: ["org/app"], now: before).isEmpty)
        let directory = try FileManager.default.attributesOfItem(atPath: folder.path)
        let file = try FileManager.default.attributesOfItem(atPath: folder.appending(path: "snoozes.sqlite3").path)
        #expect(directory[.posixPermissions] as? Int == 0o700)
        #expect(file[.posixPermissions] as? Int == 0o600)
    }

    @Test func aStorageFailureCannotReportASuccessfulSnooze() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data().write(to: folder)
        let store = SnoozeStore(directory: folder)
        await #expect(throws: (any Error).self) { try await store.set(now, for: pull("v1"), account: "me") }
    }

    @Test func rejectsDatabaseSymlinks() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let destination = folder.appending(path: "other")
        try Data().write(to: destination)
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "snoozes.sqlite3"),
                                                   withDestinationURL: destination)
        let store = SnoozeStore(directory: folder)
        await #expect(throws: (any Error).self) { try await store.set(now, for: pull("v1"), account: "me") }
        #expect(try Data(contentsOf: destination).isEmpty)
    }
}
