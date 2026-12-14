import Foundation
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
    case "$*" in *SessionPool*|*reuseSession*|*borrow*) exit 1;; esac
    evidence=$(cat)
    case "$evidence" in *unrelated*|*Other.swift*) exit 1;; esac
    for word in SessionPool browser borrow reuseSession; do
        printf '%s' "$evidence" | grep "$word" >/dev/null
    done
    case "$1" in
        --no-daemon) grep '"answer"' schema.json >/dev/null; printf '%s' '\(answer)' ;;
        --print) printf '%s' "$*" | grep '"answer"' >/dev/null
                 printf '%s' '{"is_error":false,"structured_output":\(answer)}' ;;
        *) exit 1 ;;
    esac
    """) { runner in
        try await runner.explain(selected, question: "Why borrow?", pull: pull, files: files, harness: harness)
    }
    #expect(result.answer == "It reuses a browser session.")
    #expect(result.files == ["Pool.swift"])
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
