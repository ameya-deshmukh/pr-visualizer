import Foundation
import Testing
@testable import PRCore

private let diagram = """
{"title":"What happens to the edit?","takeaway":"A dirty tab keeps its text.","nodes":[
{"kind":"decision","parent":0,"drawing":"tabs","label":"Tab B","relation":"Start","title":"Check edits","detail":"Is Tab B dirty?","replies":[1]},
{"kind":"outcome","parent":1,"drawing":"document","label":"Draft","relation":"Yes","title":"Keep text","detail":"Keep local changes.","replies":[2]}]}
"""

private func exchange(_ number: Int) -> DiagramTurn {
    DiagramTurn(question: "Edit \(number)?\n\"Quoted\"",
                response: Explanation(answer: "\(number) " + String(repeating: "🐦", count: 800), files: ["Tab.swift"]))
}

@Test func chatDiagramUsesAllExchangesWithoutTheFollowUpWindow() throws {
    let turns = (1...70).map(exchange)
    let input = try ChatDiagramRequest(subject: "Tab B\nDraft", turns: turns).input(images: [])
    #expect(input.count > 160 * 1024)
    let lines = input.split(separator: 10).filter { $0.first == 123 }
    let rows = try lines.map { try #require(JSONSerialization.jsonObject(with: $0) as? [String: Any]) }
    try #require(rows.count == turns.count + 1)
    #expect(rows.first?["subject"] as? String == "Tab B\nDraft")
    for (index, turn) in turns.enumerated() {
        let row = rows[index + 1]
        #expect(row["reply"] as? Int == index + 1)
        #expect(row["question"] as? String == turn.question)
        #expect(row["answer"] as? String == turn.response.answer)
        #expect(row["files"] as? [String] == turn.response.files)
    }
    #expect(throws: ChatDiagramError.self) { try ChatDiagramRequest(subject: "Empty", turns: []).input(images: []) }
}

@Test func chatDiagramRejectsCyclesUnsupportedLabelsAndMissingSources() throws {
    _ = try JSONSerialization.jsonObject(with: Data(ChatDiagram.schema.utf8))
    for (old, new) in [("\"parent\":1", "\"parent\":2"), ("\"parent\":0", "\"parent\":1"),
                       ("\"parent\":1", "\"parent\":0"), ("[2]", "[0]"), ("[2]", "[3]"), ("[1]", "[1,1]"),
                       ("tabs", "custom"), ("Tab B", "a very long label"), ("decision", "html"), ("Keep text", " "), ("\"Yes\"", "\"Yes\",\"url\":1")] {
        let data = Data(diagram.replacingOccurrences(of: old, with: new).utf8)
        #expect(throws: HarnessError.self) { try ChatDiagram.decode(data, count: 2) }
    }
    #expect(throws: ChatDiagramError.self) { try ChatDiagram.decode(Data(diagram.utf8), count: 3) }
}

@Test(arguments: Harness.allCases)
func chatDiagramUsesTheSelectedProviderAndSendsTextOnlyOnStdin(_ harness: Harness) async throws {
    let request = ChatDiagramRequest(subject: "Fictional tab", turns: [exchange(1), exchange(2)])
    let result = try await withFakeCLI("""
    case "$*" in *Fictional*|*Tab.swift*|*Quoted*) exit 1 ;; esac
    input=$(cat)
    for word in Fictional 'Edit 1' 'Edit 2' Tab.swift; do
        printf '%s' "$input" | grep -F "$word" >/dev/null
    done
    case "$1" in
        --no-daemon) grep 'replies' schema.json >/dev/null; printf '%s' '\(diagram)' ;;
        --print) printf '%s' '{"is_error":false,"structured_output":\(diagram)}' ;;
        *) exit 2 ;;
    esac
    """) { try await request.generate(using: $0, harness: harness) }
    #expect(result.nodes.map(\.parent) == [0, 1])
    #expect(result.nodes.last?.kind == .outcome)
}
