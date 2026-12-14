import Foundation
import Testing
@testable import PRCore

struct ConflictPromptTests {
    private let conflict = "<<<<<<< head\none\n=======\ntwo\n>>>>>>> base"
    private let answer = #"{"id":0,"resolved":true,"lines":["\tboth"],"reason":"Keep both values."}"#

    private func file(_ text: String) throws -> ConflictFile {
        try ConflictFile(path: "test.swift", mode: "100644", blob: Data(text.utf8), head: "head", base: "base")
    }

    @Test(arguments: ["\n", "\r\n"])
    func isolateEachReplacement(_ separator: String) throws {
        let original = "first\n\(conflict)\nmiddle\n\(conflict)\nlast".replacingOccurrences(of: "\n", with: separator)
        let document = try file(original)
        let prompt = try ConflictPrompt(files: [document], title: "Title")
        let deletion = #"{"id":1,"resolved":true,"lines":[],"reason":"Remove the duplicate."}"#
        let edits = try prompt.decode(Data(#"{"resolutions":[\#(answer),\#(deletion)]}"#.utf8))
        #expect(edits.map(\.line) == [2, 8])
        #expect(edits[0].ours == ["one"] && edits[0].theirs == ["two"])
        let expected = ["first", "\tboth", "middle", "last"].joined(separator: separator)
        #expect(try document.resolved(with: edits) == Data(expected.utf8))
        #expect(throws: ConflictError.self) { try document.resolved(with: [edits[0]]) }
    }

    @Test func onlyCodexReceivesBoundedEvidence() async throws {
        let document = try file("outside\n" + String(repeating: "nearby\n", count: 8) + conflict + "\n")
        _ = try JSONSerialization.jsonObject(with: Data(ConflictPrompt.schema.utf8))
        let edits = try await withFakeCLI("""
        case "$*" in *"--sandbox read-only"*"--disable shell_tool"*) ;; *) exit 1 ;; esac
        data=$(cat)
        case "$data" in *"outside"*) exit 1 ;; esac
        case "$data" in *"test.swift"*) ;; *) exit 1 ;; esac
        printf '%s' '{"resolutions":[\(answer)]}'
        """) { try await $0.resolve([document], title: "Fixture") }
        #expect(edits.first?.replacement == ["\tboth"])
        #expect(edits.first?.path == "test.swift")
    }

    @Test func declinePartialOrUnsafeOutput() throws {
        let prompt = try ConflictPrompt(files: [file(conflict)], title: "Test")
        for row in ["", answer + "," + answer, answer.replacingOccurrences(of: "true", with: "false"),
                    answer.replacingOccurrences(of: "0", with: "1"),
                    answer.replacingOccurrences(of: "both", with: "a\\nb"),
                    answer.replacingOccurrences(of: "\\tboth", with: "<<<<<<< head")] {
            #expect(throws: ConflictError.self) { try prompt.decode(Data(#"{"resolutions":[\#(row)]}"#.utf8)) }
        }
    }

    @Test func cannotResolvePartialFilesOrAmbiguousMarkers() throws {
        for blob in ["", "binary\0\(conflict)", "=======\n\(conflict)", conflict + "\n<<<<<<< head",
                     conflict.replacingOccurrences(of: "base", with: "other")] {
            #expect(throws: ConflictError.self) { try file(blob) }
        }
        let huge = try file(conflict.replacingOccurrences(of: "one", with: String(repeating: "a", count: 170_000)))
        #expect(throws: ConflictError.self) { try ConflictPrompt(files: [huge], title: "Large") }
    }
}
