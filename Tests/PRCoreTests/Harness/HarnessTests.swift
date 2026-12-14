import Foundation
import Testing
@testable import PRCore

private let pull = PullRequest(repository: "owner/project", number: 1, title: "A title", author: "dev",
                               base: "main", head: "topic", headSHA: "123", updatedAt: .now, isDraft: false)
private let file = ChangedFile(path: "Cart.swift", status: "modified", additions: 1,
                               deletions: 1, patch: "+ patch marker")
private let answer = """
{"summary":"Correct totals","steps":[{"title":"Price","detail":"Round the total",
"priority":"medium","files":["Cart.swift"],"dependsOn":[]}]}
"""

@Test func harnessValidatesEvidenceAndAcyclicSteps() throws {
    let prompt = try VisualizationPrompt(pull: pull, files: [file], mode: .flow)
    _ = try JSONSerialization.jsonObject(with: Data(prompt.schema.utf8))
    for (key, replacement) in [("Cart.swift", "../Other.swift"), ("[]", "[0]"),
                               ("medium", "urgent"), ("Price", " "), ("Price\"", "Price\",\"other\":1")] {
        let text = answer.replacingOccurrences(of: key, with: replacement)
        #expect(throws: HarnessError.self) { try prompt.decode(Data(text.utf8), for: .codex) }
    }
    #expect(throws: HarnessError.self) { try VisualizationPrompt(pull: pull, files: [], mode: .impact) }
}

@Test func harnessLimitsInputAndChangesInstructions() throws {
    let files = (0..<100).map {
        ChangedFile(path: "\($0)", status: "added", additions: 1, deletions: 0,
                    patch: String(repeating: "x", count: 30_000))
    }
    let prompts = try VisualMode.allCases.map { try VisualizationPrompt(pull: pull, files: files, mode: $0) }
    #expect(Set(prompts.map(\.input)).count == VisualMode.allCases.count)
    for prompt in prompts {
        #expect(prompt.input.count <= 160 * 1024)
        #expect(!prompt.paths.contains("99"))
    }
}

func withFakeCLI<Result>(_ script: String, timeout: Duration = .seconds(5),
                         run: (HarnessClient) async throws -> Result) async throws -> Result {
    let binary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try Data(("#!/bin/sh\nset -eu\n" + script).utf8).write(to: binary)
    defer { try? FileManager.default.removeItem(at: binary) }
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
    return try await run(HarnessClient(timeout: timeout) { _ in binary })
}

func fakeCLI(_ script: String, timeout: Duration = .seconds(5), count: Int = 1,
             harness: Harness = .codex, mode: VisualMode = .flow) async throws -> VisualResult {
    try await withFakeCLI(script, timeout: timeout) { client in
        try await client.generate(pull: pull, files: Array(repeating: file, count: count),
                                  mode: mode, harness: harness)
    }
}

@Test(arguments: Harness.allCases)
func harnessPipesEvidenceAndHandlesProviderEnvelopes(_ harness: Harness) async throws {
    let result = try await fakeCLI("""
    case "$*" in *"patch marker"*|*"A title"*) exit 1;; esac
    [ -z "${GH_TOKEN:-}${GITHUB_TOKEN:-}" ]
    grep "patch marker" >/dev/null
    case "$1" in
        --no-daemon) test -s schema.json; printf '%s' '\(answer)' ;;
        --print) printf '%s' '{"is_error":false,"structured_output":\(answer)}' ;;
        *) exit 1 ;;
    esac
    """, count: 1200, harness: harness)
    guard case .steps(let visual) = result else {
        Issue.record("Expected review steps")
        return
    }
    #expect(visual.steps.first?.files == [file.path])
}

@Test func harnessStopsOnFailureTimeoutOrCancellation() async throws {
    await #expect(throws: HarnessError.self) { try await fakeCLI("exit 1", count: 1200) }
    await #expect(throws: HarnessError.self) { try await fakeCLI("head -c 200000 /dev/zero") }
    await #expect(throws: HarnessError.self) {
        try await fakeCLI("exec sleep 5", timeout: .milliseconds(100))
    }
    let task = Task { try await fakeCLI("exec sleep 5") }
    try await Task.sleep(for: .milliseconds(80))
    task.cancel()
    await #expect(throws: CancellationError.self) { try await task.value }
}

@Test func claudeExpiredSessionProvidesSafeRecovery() async {
    do {
        _ = try await fakeCLI("""
            cat >/dev/null
            printf '%s' '{"is_error":true,"result":"OAuth session expired and could not be refreshed. secret_marker"}'
            exit 1
            """, harness: .claude)
        Issue.record("Expected authentication failure")
    } catch {
        #expect(error.localizedDescription.contains("claude auth login"))
        #expect(!error.localizedDescription.contains("secret_marker"))
        #expect(error.localizedDescription.contains("expired"))
    }
}
