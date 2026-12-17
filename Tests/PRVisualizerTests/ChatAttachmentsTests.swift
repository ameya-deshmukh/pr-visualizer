import AppKit
import Testing
import UniformTypeIdentifiers
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct ChatAttachmentsTests {
    private func bitmap() throws -> NSBitmapImageRep {
        try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 30, pixelsHigh: 20,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    }

    private func waitForLoad(_ draft: ChatAttachments) async throws {
        while draft.loading { try await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func pasteAndDropRespectLimitsAndNeverSendAutomatically() async throws {
        let draft = ChatAttachments()
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let editor = QuestionField.ImageEditor()
        editor.attachments = draft
        editor.string = "Draft text"
        let pixels = try bitmap()
        let png = try #require(pixels.representation(using: .png, properties: [:]))
        let tiff = try #require(pixels.tiffRepresentation)
        for (type, bytes) in [(NSPasteboard.PasteboardType.png, png), (.tiff, tiff)] {
            board.clearContents()
            try #require(board.setData(bytes, forType: type))
            #expect(editor.readablePasteboardTypes.contains(type))
            #expect(editor.readSelection(from: board, type: type))
            try await waitForLoad(draft)
        }
        #expect(editor.string == "Draft text")
        #expect(draft.images.count == 2)
        let drop = NSItemProvider(item: png as NSData, typeIdentifier: UTType.png.identifier)
        draft.add(providers: [drop, drop])
        try await waitForLoad(draft)
        #expect(draft.images.count == ChatImage.limit && draft.error == nil)
        draft.add(data: png)
        #expect(draft.images.count == ChatImage.limit && draft.error != nil)
        draft.remove(try #require(draft.images.first))
        #expect(draft.error == nil && draft.images.count == ChatImage.limit - 1)
        draft.add(data: Data())
        try await waitForLoad(draft)
        #expect(draft.error != nil && draft.images.count == ChatImage.limit - 1)
        draft.add(data: png)
        draft.reset()
        await Task.yield()
        #expect(!draft.loading && draft.images.isEmpty && draft.error == nil)
    }

    @Test func imagesFollowTheirThreadAndRemovedImagesStayRemoved() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appending(path: "sample.png")
        try #require(bitmap().representation(using: .png, properties: [:])).write(to: image)
        let binary = folder.appending(path: "codex")
        try Data("""
        #!/bin/sh
        input=$(cat)
        case "$*" in
            *--image*) test -s image-1.png || exit 1 ;;
            *) case "$input" in *"Just text"*) ;; *) exit 1 ;; esac ;;
        esac
        printf '%s' '{"answer":"Sample response.","files":[]}'
        """.utf8).write(to: binary)
        let runner = HarnessClient(timeout: .seconds(10), prefixArguments: [binary.path]) { _ in
            URL(fileURLWithPath: "/bin/sh")
        }
        let state = Workspace(defaults: UserDefaults(suiteName: UUID().uuidString)!, runner: runner)
        state.refresh()
        let questions = state.questions
        let draft = questions.attachments
        let target = Demo.sketchbook(for: Demo.pulls[0]).focus("Tuesday", area: "After")
        questions.select(target)
        draft.add(files: [image])
        #expect(!questions.canAsk)
        try await waitForLoad(draft)
        let attached = try #require(draft.images.first)
        #expect(questions.turns.isEmpty && questions.canAsk && !questions.asking)
        for text in ["", "How does this work?"] {
            questions.question = text
            questions.ask(in: state)
            let pending = try #require(questions.transcript.last)
            #expect(pending.reply == nil && pending.question == questions.prompt)
            #expect(pending.images == (text.isEmpty ? [attached] : []))
            while questions.asking { try await Task.sleep(for: .milliseconds(10)) }
            #expect(questions.error == nil && questions.turns.last?.images == [attached])
            let sent = try #require(questions.transcript.last)
            #expect(sent.id == pending.id && sent.images == pending.images && sent.reply != nil)
            #expect(!questions.canAsk)
        }
        questions.select(nil)
        #expect(draft.images.isEmpty)
        questions.select(target)
        #expect(draft.images == [attached])
        draft.remove(attached)
        questions.select(nil)
        questions.select(target)
        #expect(draft.images.isEmpty)
        questions.question = "Just text"
        questions.ask(in: state)
        while questions.asking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(questions.turns.count == 3 && questions.turns.last?.images == [])
    }
}
