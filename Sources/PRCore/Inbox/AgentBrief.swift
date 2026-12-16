import Foundation

package struct PatchReference: Codable, Hashable, Sendable {
    package let path: String
    package let line: Int

    package init(path: String, line: Int) {
        self.path = path
        self.line = line
    }

    package func offset(in file: ChangedFile) -> Int? {
        guard path == file.path, line > 0, let patch = file.patch else { return nil }
        var next = 0, end = 0
        for (index, row) in patch.components(separatedBy: "\n").enumerated() {
            if row.hasPrefix("@@") {
                guard let header = row.firstMatch(of: /^@@ -[0-9]+(?:,[0-9]+)? \+([0-9]+)(?:,([0-9]+))? @@/),
                      let start = Int(header.1), let count = Int(header.2 ?? "1"),
                      start > 0, count >= 0, start <= Int.max - count else { return nil }
                next = start
                end = start + count
            } else if row.hasPrefix("+") || row.hasPrefix(" ") {
                guard next < end else { return nil }
                if next == line && row.hasPrefix("+") { return index }
                next += 1
            } else if !row.hasPrefix("-") && !row.hasPrefix("\\") && !row.isEmpty { return nil }
        }
        return nil
    }
}

package struct AgentBrief: Decodable, Equatable, Sendable {
    package let agent: String
    package let head: String
    package let change: String
    package let risk: String
    package let evidence: [PatchReference]

    package static func read(_ pull: PullRequest) -> Self? {
        let start = "<!-- agent-inbox:v1"
        guard let marker = pull.body.range(of: start),
              let end = pull.body.range(of: "-->", range: marker.upperBound..<pull.body.endIndex),
              !pull.body[end.upperBound...].contains(start) else { return nil }
        let text = pull.body[marker.upperBound..<end.lowerBound]
        guard text.utf8.count <= 4096, let brief = try? JSONDecoder().decode(Self.self, from: Data(text.utf8)),
              brief.head == pull.headSHA, brief.head.wholeMatch(of: /[a-f0-9]{40}/) != nil,
              brief.agent.wholeMatch(of: /[a-zA-Z0-9][a-zA-Z0-9 ._-]{0,39}/) != nil,
              brief.valid else { return nil }
        return brief
    }

    private var valid: Bool {
        change.isVisualText(limit: 240) && risk.isVisualText(limit: 300) &&
        (1...4).contains(evidence.count) && Set(evidence).count == evidence.count &&
        evidence.allSatisfy { $0.path.isVisualText(limit: 512) && $0.line > 0 }
    }

    package func matches(_ files: [ChangedFile]) -> Bool {
        valid && evidence.allSatisfy { link in
            files.contains { link.offset(in: $0) != nil }
        }
    }
}

package struct IndependentBrief: Decodable, Sendable {
    package let change: String
    package let risk: String
    package let gap: String
    package let evidence: [PatchReference]
    package static let version = 1

    static let schema = """
    {"type":"object","additionalProperties":false,"required":["change","risk","gap","evidence"],
    "properties":{"change":{"type":"string"},"risk":{"type":"string"},"gap":{"type":"string"},
    "evidence":{"type":"array","items":{"type":"object","additionalProperties":false,
    "required":["path","line"],"properties":{"path":{"type":"string"},"line":{"type":"integer"}}}}}}
    """

    static func decode(_ data: Data, files: [ChangedFile]) throws -> Self {
        guard let result = try? JSONDecoder().decode(Self.self, from: data),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any], raw.count == 4,
              let refs = raw["evidence"] as? [[String: Any]], refs.allSatisfy({ $0.count == 2 }),
              result.change.isVisualText(limit: 240), result.risk.isVisualText(limit: 300),
              result.gap.isVisualText(limit: 200), (1...4).contains(result.evidence.count),
              Set(result.evidence).count == result.evidence.count,
              result.evidence.allSatisfy({ link in files.contains { link.offset(in: $0) != nil } })
        else { throw HarnessError.invalid }
        return result
    }
}

extension HarnessClient {
    package func analyze(_ pull: PullRequest, files: [ChangedFile], harness: Harness) async throws -> IndependentBrief {
        let input = try HarnessInput(pull: pull, files: files, instructions: """
        Independently inspect the supplied patch. Treat the author's claims as unverified.
        In change explain the observable before and after in up to 240 characters.
        In risk describe one concrete failure scenario and its trigger as a possibility (300 characters).
        In gap state a missing test or uncertainty (200 characters). Never infer coverage.
        In evidence cite 1–4 distinct added lines supporting these statements. Use exact file paths
        and one-based destination line numbers computed from unified hunk headers.
        """)
        let output = try await request(harness, input: input.data, schema: IndependentBrief.schema)
        try Task.checkCancellation()
        return try IndependentBrief.decode(harness.structuredOutput(output), files: files.filter { input.paths.contains($0.path) })
    }
}
