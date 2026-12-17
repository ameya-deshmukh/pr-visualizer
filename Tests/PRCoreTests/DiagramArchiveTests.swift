import CoreGraphics
import Foundation
import Testing
@testable import PRCore

struct DiagramArchiveTests {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let pull = DiagramScope(account: "me", repository: "Org/App", number: 42)

    private func picture() throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: 15, height: 10, bitsPerComponent: 8, bytesPerRow: 60,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.1, green: 0.7, blue: 0.5, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 15, height: 10))
        return try #require(context.makeImage())
    }

    @Test func restoresPixelsAndIndexesByAccountPRThreadAndRevision() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DiagramArchive(directory: directory)
        let image = try picture()
        let thread = UUID()
        let original = try await store.save(image, in: pull, revision: "abc", style: .eagle)
        let chat = try await store.save(image, in: pull, revision: "abc", style: .eagle, thread: thread, kind: .example)
        let updated = try await store.save(image, in: pull, revision: "def", style: .eagle)
        let reopened = DiagramArchive(directory: directory)
        let list = try await reopened.list(pull)
        #expect(list.map(\.id) == [updated, chat, original])
        #expect(list.map(\.revision) == ["def", "abc", "abc"])
        #expect(list[1].thread == thread && list[1].kind == .example && list[1].style == .eagle)
        #expect(list[1].date <= list[0].date)
        let restored = try await reopened.image(chat, in: pull)
        #expect(restored.width == 15 && restored.height == 10)
        #expect(try await reopened.pulls(account: "ME", repositories: ["Org/App"]) == [pull])
        #expect(try await reopened.pulls(account: "me", repositories: ["Org/Other"]).isEmpty)
        for scope in [DiagramScope(account: "other", repository: "Org/App", number: 42),
                      DiagramScope(account: "me", repository: "Org/Other", number: 42),
                      DiagramScope(account: "me", repository: "Org/App", number: 43)] {
            #expect(try await reopened.list(scope).isEmpty)
            await #expect(throws: DiagramArchive.Failure.image) { try await reopened.image(chat, in: scope) }
            try await reopened.delete(chat, in: scope)
        }
        #expect(try await reopened.list(pull).count == 3)
        try await reopened.delete(chat, in: pull)
        #expect(try await store.list(pull).map(\.id) == [updated, original])
        await #expect(throws: DiagramArchive.Failure.image) { try await store.image(chat, in: pull) }
        let file = directory.appending(path: "history.sqlite")
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)
        #expect(try FileManager.default.attributesOfItem(atPath: directory.path)[.posixPermissions] as? Int == 0o700)
    }

    @Test func duplicatesUseOneSlotAndFullLibrariesNeverDiscardSavedWork() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = DiagramArchive(directory: directory)
        let image = try picture()
        for i in 0..<60 {
            _ = try await store.save(image, in: pull, revision: "\(i)", style: .flow)
        }
        let duplicate = try await store.save(image, in: pull, revision: "0", style: .flow)
        await #expect(throws: DiagramArchive.Failure.full) {
            try await store.save(image, in: pull, revision: "60", style: .flow)
        }
        let list = try await store.list(pull)
        #expect(list.count == 60 && list.last?.id == duplicate)
        try await store.delete(duplicate, in: pull)
        _ = try await store.save(image, in: pull, revision: "60", style: .flow)
        #expect(try await store.list(pull).first?.revision == "60")
    }

    @Test func rejectsSymlinkedHistory() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appending(path: "other")
        try Data().write(to: destination)
        try FileManager.default.createSymbolicLink(at: directory.appending(path: "history.sqlite"), withDestinationURL: destination)
        let store = DiagramArchive(directory: directory)
        await #expect(throws: DiagramArchive.Failure.database) { try await store.list(pull) }
        #expect(try Data(contentsOf: destination).isEmpty)
    }
}
