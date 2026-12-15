import Foundation
import ImageIO
import Testing
@testable import PRCore

private let pull = PullRequest(repository: "demo/tabs", number: 5, title: "Reuse browser sessions",
                               author: "test", base: "main", head: "tabs", headSHA: "abc",
                               updatedAt: .now, isDraft: false)
private let selected = DiagramSelection(text: "SessionPool", context: "After · acquire a browser",
                                        files: ["Pool.swift"])
private let files = [
    ChangedFile(path: "Other.swift", status: "modified", additions: 1, deletions: 0, patch: "+ unrelated"),
    ChangedFile(path: "Pool.swift", status: "modified", additions: 1, deletions: 0, patch: "+ reuseSession()")
]

@Test(arguments: Harness.allCases)
func explanationUsesSelectedHarnessAndOnlyCitedEvidence(_ harness: Harness) async throws {
    let answer = #"{"answer":"It reuses a browser session.","files":["Pool.swift"]}"#
    let result = try await withFakeCLI("""
    case "$*" in *SessionPool*|*reuseSession*|*borrow*|*lifetime*|*sharedPool*) exit 1;; esac
    evidence=$(cat)
    case "$evidence" in *unrelated*|*Other.swift*) exit 1;; esac
    for word in SessionPool browser borrow reuseSession lifetime sharedPool; do
        printf '%s' "$evidence" | grep "$word" >/dev/null
    done
    case "$1" in
        --no-daemon) grep '"answer"' schema.json >/dev/null; printf '%s' '\(answer)' ;;
        --print) printf '%s' "$*" | grep '"answer"' >/dev/null
                 printf '%s' '{"is_error":false,"structured_output":\(answer)}' ;;
        *) exit 1 ;;
    esac
    """) { runner in
        let previous = DiagramTurn(question: "Which pool manages the lifetime?",
                                   response: Explanation(answer: "The sharedPool.", files: ["Pool.swift"]))
        return try await runner.explain(selected, question: "Why borrow?", history: [previous],
                                        pull: pull, files: files, harness: harness)
    }
    #expect(result.answer == "It reuses a browser session.")
    #expect(result.files == ["Pool.swift"])
}

@Test func threadUsesRecentWholeTurnsInOrderAndKeepsTheCitedPatch() throws {
    let history = (0..<40).map { index in
        DiagramTurn(question: "Question \(index)\n\"quoted\"",
                    response: Explanation(answer: "Answer \(index) " + String(repeating: "🌱", count: 500),
                                          files: ["Pool.swift", "Other.swift"]))
    }
    let initial = try selected.evidence(question: "And then?", pull: pull, files: files)
    let followUp = try selected.evidence(question: "And then?", history: history, pull: pull, files: files)
    #expect(followUp.data.count - initial.data.count <= 24 * 1024)
    #expect(followUp.paths == initial.paths)
    let lines = followUp.data.split(separator: 10).filter { $0.first == 123 }
    let rows = try lines.map { try #require(JSONSerialization.jsonObject(with: $0) as? [String: Any]) }
    let prior = rows.dropLast(3)
    #expect(prior.count >= 2 && prior.count < history.count)
    for (row, turn) in zip(prior, history.suffix(prior.count)) {
        #expect(row["priorQuestion"] as? String == turn.question)
        #expect(row["priorAnswer"] as? String == turn.response.answer)
        #expect(row["priorFiles"] as? [String] == ["Pool.swift"])
    }
    #expect(rows.suffix(3).first?["question"] as? String == "And then?")
    #expect(rows.last?["patch"] as? String == files.last?.patch)
}

@Test func explanationRequiresValidEvidenceAndOutput() throws {
    let evidence = try selected.evidence(question: "", pull: pull, files: files)
    #expect(evidence.paths == ["Pool.swift"])
    #expect(throws: HarnessError.self) { try selected.evidence(question: "", pull: pull, files: [files[0]]) }
    for response in [#"{"answer":"Missing context.","files":["Other.swift"]}"#,
                     #"{"answer":"OK","files":["Pool.swift","Pool.swift"]}"#,
                     #"{"answer":"   ","files":[]}"#, #"{"answer":"OK","files":[],"extra":true}"#] {
        #expect(throws: HarnessError.self) { try Explanation.decode(Data(response.utf8), paths: evidence.paths) }
    }
}

@Test func focusAndQuestionAreEscapedAsData() throws {
    let question = "Why \"borrow\"?\nShow a second example."
    let evidence = try selected.evidence(question: question, pull: pull, files: files)
    let lines = evidence.data.split(separator: 10).filter { $0.first == 123 }
    #expect(lines.count == 3)
    let row = try JSONDecoder().decode([String: String].self, from: #require(lines.first))
    #expect(row["selection"] == selected.text)
    #expect(row["question"] == question)
}

private func screenshot() throws -> ChatImage {
    let context = try #require(CGContext(data: nil, width: 3000, height: 150, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let bytes = NSMutableData()
    let out = try #require(CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil))
    let metadata = [kCGImagePropertyPNGDictionary: [kCGImagePropertyPNGDescription: "local-private-metadata"]]
    CGImageDestinationAddImage(out, try #require(context.makeImage()), metadata as CFDictionary)
    try #require(CGImageDestinationFinalize(out))
    try #require((bytes as Data).range(of: Data("local-private-metadata".utf8)) != nil)
    return try ChatImage(data: bytes as Data)
}

@Test func chatDiagramOnlyResendsUniqueScreenshotsOnRequest() async throws {
    let image = try screenshot()
    let turn = DiagramTurn(question: "What changed?", response: Explanation(answer: "Tabs.", files: []), images: [image])
    let request = ChatDiagramRequest(subject: "Compare", turns: [turn, turn])
    #expect(request.images == [image])
    for include in [false, true] {
        let input = try request.input(images: include ? request.images : [])
        let lines = input.split(separator: 10).filter { $0.first == 123 }.dropFirst()
        for line in lines {
            let fields = try #require(JSONSerialization.jsonObject(with: line) as? [String: Any])
            #expect(fields["images"] as? [Int] == (include ? [1] : []))
        }
    }
    await #expect(throws: ChatImageError.self) {
        try await request.generate(using: HarnessClient { _ in nil }, harness: .claude, includeImages: true)
    }
}

@Test func screenshotsAreScaledAndSanitizedBeforeSending() throws {
    let image = try screenshot()
    #expect(image.thumbnail.width == 200)
    let source = try #require(CGImageSourceCreateWithData(image.png as CFData, nil))
    #expect(CGImageSourceCreateImageAtIndex(source, 0, nil)?.width == 2560)
    #expect(image.png.range(of: Data("local-private-metadata".utf8)) == nil)
    #expect(throws: ChatImageError.self) { try ChatImage(data: Data("unsupported".utf8)) }
    #expect(throws: ChatImageError.self) { try ChatImage(file: URL(string: "https://example.com/photo.png")!) }
}

@Test func codexAttachesOnlyActiveImagesAndDeletesTheStagedFiles() async throws {
    let image = try screenshot()
    let marker = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: marker) }
    let script = """
    printf '%s' "$PWD" > '\(marker.path)'
    count=0
    while test "$#" -gt 0; do
        if test "$1" = "--image"; then
            shift
            count=$((count+1))
            test "$1" = "image-$count.png"
            test -s "$1"
            test "$(stat -f '%Lp' "$1")" = 600
        fi
        shift
    done
    test "$count" = 2
    cat | grep 'untrusted evidence' >/dev/null
    printf '%s' '{"answer":"The screens differ.","files":["Pool.swift"]}'
    """
    let prior = DiagramTurn(question: "Before?", response: Explanation(answer: "Before.", files: []), images: [image])
    _ = try await withFakeCLI(script) {
        try await $0.explain(selected, question: "Compare.", history: [prior], images: [image, image],
                             pull: pull, files: files, harness: .codex)
    }
    let folder = try String(contentsOf: marker, encoding: .utf8)
    #expect(!FileManager.default.fileExists(atPath: folder))

    let runner = HarnessClient { _ in nil }
    await #expect(throws: ChatImageError.self) {
        try await runner.explain(selected, question: "", images: [image], pull: pull, files: files, harness: .claude)
    }
    await #expect(throws: ChatImageError.self) {
        try await runner.explain(selected, question: "", images: Array(repeating: image, count: ChatImage.limit + 1),
                                 pull: pull, files: files, harness: .codex)
    }
}
