import Foundation

/// Only the static schema goes in arguments or on disk. All PR data goes over stdin.
struct VisualizationPrompt {
    private static let stepSchema = """
    {"type":"object","additionalProperties":false,"required":["summary","steps"],
     "properties":{"summary":{"type":"string"},"steps":{"type":"array","items":{
        "type":"object","additionalProperties":false,
        "required":["title","detail","priority","files","dependsOn"],
        "properties":{"title":{"type":"string"},"detail":{"type":"string"},
          "priority":{"type":"string","enum":["low","medium","high"]},
          "files":{"type":"array","items":{"type":"string"}},
          "dependsOn":{"type":"array","items":{"type":"integer"}}}}}}}
    """

    let mode: VisualMode
    private let eagle: EaglePrompt?
    var schema: String { eagle?.schema ?? (mode == .sketchbook ? Sketchbook.schema : Self.stepSchema) }
    private let evidence: HarnessInput
    var input: Data { evidence.data }
    var paths: Set<String> { evidence.paths }

    init(pull: PullRequest, files: [ChangedFile], mode: VisualMode, map: RepositoryMap? = nil,
         edit: DiagramEdit? = nil) throws {
        self.mode = mode
        let files = edit?.prioritizingCitations(in: files) ?? files
        let direction: String
        switch mode {
        case .eagle:
            let assets = map ?? RepositoryMap.build(paths: files.map(\.path), origin: .changes)
            let prompt = try EaglePrompt(map: assets, pull: pull, files: files, edit: edit)
            eagle = prompt
            evidence = prompt.evidence
            return
        case .sketchbook:
            direction = Sketchbook.instructions
        case .flow:
            direction = "Map how data or behavior moves through the change. Start with an entry point. Connect every later step to at least one earlier step."
        case .impact:
            direction = "Group the change by affected subsystem, highest risk first. Explain possible user impact and failure modes."
        case .walkthrough:
            direction = "Plan a code review in reading order. Each step should explain the change and one concrete check to perform."
        }
        eagle = nil
        let instructions = mode == .sketchbook ? direction : """
        \(direction) Write a one-sentence summary and 1 to 7 steps.
        Give each step a short title (under 30 characters), a detail of one or two sentences and a review
        priority of low, medium or high. Cite 1 to 8 exact changed paths per step in files. Use dependsOn
        for zero-based indices of earlier prerequisite steps only, or [] if none.
        """
        evidence = try HarnessInput(pull: pull, files: files,
                                    instructions: "Produce a pull request visualization. \(instructions)",
                                    edit: edit?.context(for: mode, map: map))
    }

    func decode(_ output: Data, for harness: Harness) throws -> VisualResult {
        let data = try harness.structuredOutput(output)
        if let eagle { return .eagle(eagle.map, try eagle.decode(data)) }
        if mode == .sketchbook { return .sketchbook(try Sketchbook.decode(data, paths: paths)) }
        guard let visual = try? JSONDecoder().decode(Visualization.self, from: data),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object.count == 2, let rows = object["steps"] as? [[String: Any]],
              rows.allSatisfy({ $0.count == 5 }), (1...7).contains(visual.steps.count),
              visual.summary.isVisualText(limit: 600) else { throw HarnessError.invalid }
        for (index, step) in visual.steps.enumerated() {
            guard step.title.isVisualText(limit: 52), step.detail.isVisualText(limit: 600),
                  (1...8).contains(step.files.count), Set(step.files).count == step.files.count,
                  paths.isSuperset(of: step.files), Set(step.dependsOn).count == step.dependsOn.count,
                  step.dependsOn.allSatisfy({ (0..<index).contains($0) }),
                  mode != .flow || index == 0 || !step.dependsOn.isEmpty else {
                throw HarnessError.invalid
            }
        }
        return .steps(visual)
    }
}

extension String {
    func isVisualText(limit: Int) -> Bool {
        !trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        count <= limit && rangeOfCharacter(from: .controlCharacters) == nil
    }
}
