import Foundation

/// The app owns the path through a lesson. The provider evaluates just the current answer.
public struct SocraticLesson: Sendable {
    public enum Stage: String, CaseIterable, Sendable {
        case predict, trace, challenge

        var goal: String {
            switch self {
            case .predict: "Predict a concrete before/after outcome for one input."
            case .trace: "Trace why that outcome occurs through the relevant component boundaries and state changes."
            case .challenge: "Vary one assumption. Ask for an edge case and a test or invariant that distinguishes outcomes."
            }
        }

        var next: Self? {
            switch self {
            case .predict: .trace
            case .trace: .challenge
            case .challenge: nil
            }
        }
    }

    public enum Action: Equatable, Sendable {
        case start, answer(String), hint, explain

        var instruction: String {
            switch self {
            case .start: "Ask the first diagnostic question. Leave feedback empty. Do not teach or reveal the answer."
            case .answer: "Evaluate the learnerAnswer against the last question and patches. Only advance on demonstrated reasoning."
            case .hint: "Give a small clue in feedback, then ask a narrower question without revealing the solution."
            case .explain: "Explain the current answer briefly in feedback. Retest the same idea from a different angle."
            }
        }
    }

    public struct Turn: Sendable {
        public let action: Action
        public let feedback, question: String
        public let files: [String]
    }

    public static let answerLimit = 1000
    public static func validAnswer(_ answer: String) -> Bool {
        !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            answer.count <= answerLimit && answer.utf8.count <= 4096
    }
    public private(set) var stage: Stage? = .predict
    public private(set) var turns: [Turn] = []

    public init() {}

    public static func evidence(_ files: [ChangedFile], focus: DiagramSelection?) -> [ChangedFile] {
        let paths = focus.map { Set($0.files) }
        return files.filter { file in
            (paths?.contains(file.path) ?? true) && file.patch?.isEmpty == false
        }
    }

    public func responding(to action: Action, focus: DiagramSelection?, pull: PullRequest, files: [ChangedFile],
                           harness: Harness, using runner: HarnessClient) async throws -> Self {
        guard let stage, turns.isEmpty == (action == .start) else { throw HarnessError.invalid }
        let input = try evidence(for: action, stage: stage, pull: pull, files: files, focus: focus)
        let output = try await runner.request(harness, input: input.data, schema: Reply.schema)
        let data = try harness.structuredOutput(output)
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any], raw.count == 4,
              (1...2).contains(reply.files.count), Set(reply.files).count == reply.files.count,
              input.paths.isSuperset(of: reply.files),
              action == .start ? reply.feedback.isEmpty : reply.feedback.isVisualText(limit: 480),
              !reply.feedback.contains("?") else { throw HarnessError.invalid }

        var updated = self
        if reply.advance {
            guard case .answer = action else { throw HarnessError.invalid }
            updated.stage = stage.next
        }
        let question = reply.question
        if updated.stage == nil {
            guard question.isEmpty else { throw HarnessError.invalid }
        } else {
            guard question.isVisualText(limit: 360), question.last == "?",
                  !question.dropLast().contains("?") else { throw HarnessError.invalid }
        }
        updated.turns.append(Turn(action: action, feedback: reply.feedback, question: question, files: reply.files))
        return updated
    }

    private struct Reply: Decodable {
        let advance: Bool
        let feedback, question: String
        let files: [String]

        static let schema = """
        {"type":"object","additionalProperties":false,"required":["advance","feedback","question","files"],
         "properties":{"advance":{"type":"boolean"},"feedback":{"type":"string"},"question":{"type":"string"},
         "files":{"type":"array","items":{"type":"string"}}}}
        """
    }

    private func evidence(for action: Action, stage: Stage, pull: PullRequest, files: [ChangedFile],
                          focus: DiagramSelection?) throws -> HarnessInput {
        var context = Data()
        if let focus {
            context += try HarnessInput.jsonLine(["selection": focus.text.utf8Prefix(2048),
                                                  "diagram": focus.context.utf8Prefix(8192)])
        }
        var recent: [Data] = []
        var remaining = 24 * 1024
        for turn in turns.suffix(6).reversed() {
            var row = ["feedback": turn.feedback, "question": turn.question]
            if case .answer(let answer) = turn.action { row["priorAnswer"] = answer }
            let line = try HarnessInput.jsonLine(row)
            guard line.count <= remaining else { break }
            recent.append(line)
            remaining -= line.count
        }
        for line in recent.reversed() { context += line }
        if case .answer(let answer) = action {
            guard Self.validAnswer(answer) else { throw HarnessError.invalid }
            context += try HarnessInput.jsonLine(["learnerAnswer": answer])
        }
        return try HarnessInput(pull: pull, files: Self.evidence(files, focus: focus), instructions: """
        Be a Socratic tutor for a reviewer learning this PR end to end. Anchor to the selection if present.
        The diagram and earlier replies are fallible. Use patch evidence and distinguish assumptions from facts.
        Stay with the same concrete scenario across turns. Prior rows pair a priorAnswer with the response to it.
        Current goal: \(stage.goal)
        \(action.instruction)
        Set advance false for start, hint, explain, or an incomplete or wrong answer. Stay on the current goal.
        Probe a specific gap in reasoning. After two unsuccessful attempts explain briefly and retest.
        When a learnerAnswer earns advance, set advance true, say why in feedback, then:
        \(stage.next?.goal ?? "Leave question empty. Summarize the demonstrated reasoning and remaining uncertainty.")
        Use short plain sentences. Feedback is a statement under 440 characters with no question marks.
        Ask exactly one question under 320 characters ending in a single ? unless finished. No hints after it.
        Cite one or two exact supplied patch paths in files. No grades, flattery or review verdicts.
        """, focus: context)
    }
}
