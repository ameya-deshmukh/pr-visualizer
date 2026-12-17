import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

struct DiagramEditTests {
    @Test(arguments: VisualMode.allCases)
    func editKeepsCurrentPictureAndSchema(mode: VisualMode) throws {
        let pull = Demo.pulls[0]
        let map = Demo.eagleMap(for: pull)
        let files = Demo.files(for: pull)
        let visual = Demo.visualization(for: pull, mode: mode)
        let text = #"Show a concrete example for "notes"."#
        let edit = try #require(DiagramEdit(request: text, current: visual))
        let initial = try VisualizationPrompt(pull: pull, files: files, mode: mode, map: map)
        let prompt = try VisualizationPrompt(pull: pull, files: files, mode: mode, map: map, edit: edit)
        #expect(initial.schema == prompt.schema && prompt.paths == initial.paths)
        #expect(!String(decoding: initial.input, as: UTF8.self).contains("editRequest"))
        let lines = String(decoding: prompt.input, as: UTF8.self).split(separator: "\n")
        let line = try #require(lines.first { $0.hasPrefix("{") })
        let row = try #require(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
        #expect(row["editRequest"] as? String == text)
        let picture = try #require(row["currentDiagram"] as? [String: Any])
        let encoded = try JSONSerialization.data(withJSONObject: picture)
        #expect(try prompt.decode(encoded, for: .codex) == visual)
        #expect(throws: HarnessError.self) { try prompt.decode(Data("{}".utf8), for: .codex) }
    }

    @Test func rejectsInvalidEditsAndDifferentMaps() throws {
        let current = Demo.visualization(for: Demo.pulls[0], mode: .eagle)
        for request in [" ", "bad\nrequest", String(repeating: "🙂", count: DiagramEdit.limit + 1)] {
            #expect(DiagramEdit(request: request, current: current) == nil)
        }
        let edit = try #require(DiagramEdit(request: "Explain a conflict", current: current))
        let other = RepositoryMap.build(paths: ["other.js"], origin: .changes)
        #expect(throws: HarnessError.self) { try edit.context(for: .eagle, map: other) }
        #expect(throws: HarnessError.self) { try edit.context(for: .sketchbook, map: nil) }
    }

    @Test func editKeepsCitationsInsideTheInputBudget() throws {
        let pull = Demo.pulls[0]
        let diagram = Demo.visualization(for: pull, mode: .flow)
        let edit = try #require(DiagramEdit(request: "Explain the guard", current: diagram))
        let padding = (1...20).map {
            ChangedFile(path: "unrelated-\($0)", status: "added", additions: 1,
                        deletions: 0, patch: String(repeating: "x", count: 12_288))
        }
        let files = Demo.files(for: pull)
        let prompt = try VisualizationPrompt(pull: pull, files: padding + files, mode: .flow, edit: edit)
        #expect(prompt.input.count <= 160 * 1024)
        #expect(prompt.paths.isSuperset(of: files.map(\.path)))
    }
}
