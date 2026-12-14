import Foundation

/// A particular phrase or item and its surrounding diagram text. Only its cited patches are sent.
public struct DiagramSelection: Hashable, Sendable {
    public let text: String
    public let context: String
    public let files: [String]

    public init(text: String, context: String, files: [String]) {
        self.text = text
        self.context = context
        self.files = files
    }

    func evidence(question: String, pull: PullRequest, files: [ChangedFile]) throws -> HarnessInput {
        let cited = Set(self.files)
        return try HarnessInput(pull: pull, files: files.filter { cited.contains($0.path) }, instructions: """
        Explain the selection in this PR diagram to a developer unfamiliar with this code.
        Answer the optional question about it. If blank, say what the selection means, how it works
        here, and why it matters to this change. Use two to four short sentences and one concrete
        example if useful. Explain relationships between selected components. Avoid a general PR recap.
        The diagram is a generated interpretation. Prefer the supplied code excerpts if they disagree.
        Distinguish evidence from inference. If evidence is missing, say what cannot be determined.
        Return a plain text answer in one paragraph and up to three supporting exact file paths in files.
        Use an empty array when no file supports the answer.
        """, focus: ["selection": text.utf8Prefix(2048), "diagram": context.utf8Prefix(8192),
                     "question": question.utf8Prefix(2048)])
    }
}

public struct Explanation: Decodable, Equatable, Sendable {
    public let answer: String
    public let files: [String]

    static let schema = """
    {"type":"object","additionalProperties":false,"required":["answer","files"],
     "properties":{"answer":{"type":"string"},"files":{"type":"array","items":{"type":"string"}}}}
    """

    static func decode(_ data: Data, paths: Set<String>) throws -> Self {
        guard let result = try? JSONDecoder().decode(Self.self, from: data),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object.count == 2, result.answer.isVisualText(limit: 1600),
              result.files.count <= 3, Set(result.files).count == result.files.count,
              paths.isSuperset(of: result.files) else { throw HarnessError.invalid }
        return result
    }
}
