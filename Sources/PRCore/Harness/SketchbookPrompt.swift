import Foundation

extension Sketchbook {
    static let instructions = """
    Explain the most important behavior change as a before-and-after picture story for a newcomer.
    Pick ONE concrete input, event or decision. Give the topic a short name (2–4 words) and ask a
    plain-language question (under 75 characters) that makes the consequence worth understanding.
    Both rows use the SAME start. In each row show the action taken and the observable outcome.
    Explain why the outcome follows in one or two short sentences (under 200 characters per row).
    Draw what actually happens. For each scene choose a drawing, put a tiny specific value or name on
    it (label, up to 10 characters), and write a 2–4 word caption (up to 28 characters). Use a mark
    only if it adds meaning. Reuse the same object for comparable results with different values.
    Give a concrete example in 2–3 sentences using the same inputs and results as the drawings.
    Use backticks for literal values or identifiers only. Cite 1–8 relevant exact changed paths in files.
    For tests, docs or refactors, show what the reader or developer can now learn or do. If evidence
    is incomplete, state the limits. Avoid generic praise, review checklists and speculative claims.
    """

    static let schema: String = {
        let drawings = Scene.Drawing.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
        let marks = Scene.Mark.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
        let scene = """
        {"type":"object","additionalProperties":false,"required":["drawing","label","caption","mark"],
         "properties":{"drawing":{"type":"string","enum":[\(drawings)]},"label":{"type":"string"},
                       "caption":{"type":"string"},"mark":{"type":"string","enum":[\(marks)]}}}
        """
        let lane = """
        {"type":"object","additionalProperties":false,"required":["explanation","action","outcome"],
         "properties":{"explanation":{"type":"string"},"action":\(scene),"outcome":\(scene)}}
        """
        return """
        {"type":"object","additionalProperties":false,
         "required":["topic","question","start","before","after","example","files"],
         "properties":{"topic":{"type":"string"},"question":{"type":"string"},"start":\(scene),
                       "before":\(lane),"after":\(lane),"example":{"type":"string"},
                       "files":{"type":"array","items":{"type":"string"}}}}
        """
    }()

    static func decode(_ data: Data, paths: Set<String>) throws -> Self {
        // Codable ignores unknown fields. Compare objects to catch extras at every depth.
        guard let story = try? JSONDecoder().decode(Self.self, from: data),
              let input = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
              input.isEqual(try JSONSerialization.jsonObject(with: JSONEncoder().encode(story))),
              story.topic.isVisualText(limit: 60), story.question.isVisualText(limit: 130),
              story.example.isVisualText(limit: 500),
              story.before.explanation.isVisualText(limit: 300),
              story.after.explanation.isVisualText(limit: 300),
              story.before != story.after, (1...8).contains(story.files.count),
              Set(story.files).count == story.files.count, paths.isSuperset(of: story.files)
        else { throw HarnessError.invalid }
        for scene in [story.start, story.before.action, story.before.outcome,
                      story.after.action, story.after.outcome] {
            guard scene.label.isVisualText(limit: 16), scene.caption.isVisualText(limit: 42)
            else { throw HarnessError.invalid }
        }
        return story
    }
}
