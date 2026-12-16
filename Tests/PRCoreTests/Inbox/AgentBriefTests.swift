import Foundation
import Testing
@testable import PRCore

struct AgentBriefTests {
    let file = ChangedFile(path: "Cart.swift", status: "modified", additions: 2, deletions: 1,
                           patch: "@@ -2,2 +4,2 @@ func price\n line\n-old\n+new\n@@ -9,0 +12 @@\n+test")
    let sha = String(repeating: "a", count: 40)
    var json: String {
        #"{"change":"Round taxes once","risk":"Check refunds","gap":"No refund case","evidence":[{"path":"Cart.swift","line":5}]}"#
    }
    func pull(_ body: String = "") -> PullRequest {
        .init(repository: "test/app", number: 1, title: "Tax", author: "owner", base: "main",
              head: "tax", headSHA: sha, updatedAt: .now, isDraft: false, body: body)
    }

    @Test func briefRequiresThisRevisionAndEvidence() throws {
        let body = "<!-- agent-inbox:v1\n" + "{\"head\":\"\(sha)\",\"agent\":\"Codex\"," + json.dropFirst() + "\n-->"
        let claim = try #require(AgentBrief.read(pull(body)))
        #expect(claim.matches([file]))
        #expect(!claim.matches([]))
        #expect(AgentBrief.read(pull(body + body)) == nil)
        #expect(AgentBrief.read(pull(body.replacingOccurrences(of: sha, with: "stale"))) == nil)
        #expect(AgentBrief.read(pull(body.replacingOccurrences(of: "Codex", with: "bad\\nname"))) == nil)
        #expect(PatchReference(path: file.path, line: 12).offset(in: file) == 5)
        #expect(PatchReference(path: file.path, line: 4).offset(in: file) == nil)
    }

    @Test func independentChecksRejectFabricatedOrExtraFields() async throws {
        for bad in [json.replacingOccurrences(of: "Cart", with: "Missing"),
                    json.replacingOccurrences(of: ":5", with: ":7"),
                    json.replacingOccurrences(of: ":5", with: ":5,\"extra\":true")] {
            #expect(throws: HarnessError.self) { try IndependentBrief.decode(Data(bad.utf8), files: [file]) }
        }
        try await withFakeCLI("cat >/dev/null; printf '%s' '\(json)'") { runner in
            let answer = try await runner.analyze(pull(), files: [file], harness: .codex)
            #expect(answer.evidence.first?.line == 5)
        }
    }
}
