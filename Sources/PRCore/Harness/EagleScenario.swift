import Foundation

/// A narrated simulation of one input through the same system on both sides of the patch.
public struct EagleScenario: Codable, Hashable, Sendable {
    public struct Step: Codable, Hashable, Sendable {
        public let node: Int
        public let action, signal, detail: String

        public init(_ node: Int, _ action: String, _ signal: String, _ detail: String) {
            self.node = node
            self.action = action
            self.signal = signal
            self.detail = detail
        }
    }

    public let title, setup, edgeCase, change: String
    public let before, after: [Step]
    public let files: [String]

    public init(title: String, setup: String, edgeCase: String, change: String,
                before: [Step], after: [Step], files: [String]) {
        self.title = title
        self.setup = setup
        self.edgeCase = edgeCase
        self.change = change
        self.before = before
        self.after = after
        self.files = files
    }

    func valid(on map: RepositoryMap, paths: Set<String>) -> Bool {
        let indices = map.components.indices
        return map.isValid && title.isVisualText(limit: 86) && setup.isVisualText(limit: 180) &&
            edgeCase.isVisualText(limit: 170) && change.isVisualText(limit: 210) &&
            (1...8).contains(files.count) && Set(files).count == files.count && paths.isSuperset(of: files) &&
            (3...6).contains(before.count) && (3...6).contains(after.count) &&
            before.first?.node == after.first?.node && before != after &&
            (before + after).allSatisfy {
                indices.contains($0.node) && $0.action.isVisualText(limit: 52) &&
                $0.signal.isVisualText(limit: 32) && $0.detail.isVisualText(limit: 200)
            }
    }
}

struct EaglePrompt {
    let map: RepositoryMap
    let evidence: HarnessInput

    init(map: RepositoryMap, pull: PullRequest, files: [ChangedFile]) throws {
        guard map.isValid else { throw HarnessError.invalid }
        self.map = map
        var nodes: [[String: Any]] = []
        for plane in map.planes {
            for component in plane.components {
                nodes.append(["node": nodes.count, "plane": plane.name, "component": component.name])
            }
        }
        evidence = try HarnessInput(pull: pull, files: files, instructions: """
        Storyboard a single concrete example of this PR for an animated system map. Simulate it twice,
        first before this patch, then after. Start both runs with exactly the same input and node.
        Pick an edge case that makes the difference visible. Use the same tiny example values throughout.
        title: a specific plain-language question (max 86 characters). setup: initial event and values
        (max 180). edgeCase: the tricky condition to watch (max 170). change: what changed and why it
        fixes or mitigates that case (max 210). For a refactor show which invariant holds and what changed
        internally. Never invent a bug, a fix or a measured result. State uncertainty if evidence is thin.
        before and after: 3 to 6 chronological steps EACH, including the trigger, the decision that
        matters, and an observable outcome. Each step has node (one of the supplied numeric IDs),
        action (a verb phrase, max 52), signal (a concrete value/state, max 32) and detail (one short
        sentence on cause and effect, max 200). End each run with the observed result as the last signal.
        Aim for 10 to 16 words per detail so the user can read while the sequence plays.
        The fixed map is inferred from filenames. Use its nodes as visual landmarks, never as evidence
        of actual calls. Reuse the nearest relevant node if a new subsystem is absent. Keep unrelated
        components idle. Cite 1 to 8 exact changed paths in files. Do not claim to run the code.
        """, focus: HarnessInput.jsonLine(["map": nodes]))
    }

    var schema: String {
        let ids = map.components.indices.map(String.init).joined(separator: ",")
        let run = """
        {"type":"array","items":{"type":"object","additionalProperties":false,
         "required":["node","action","signal","detail"],"properties":{
         "node":{"type":"integer","enum":[\(ids)]},"action":{"type":"string"},
         "signal":{"type":"string"},"detail":{"type":"string"}}}}
        """
        return """
        {"type":"object","additionalProperties":false,
         "required":["title","setup","edgeCase","change","before","after","files"],
         "properties":{"title":{"type":"string"},"setup":{"type":"string"},"edgeCase":{"type":"string"},
         "change":{"type":"string"},"before":\(run),"after":\(run),
         "files":{"type":"array","items":{"type":"string"}}}}
        """
    }

    func decode(_ data: Data) throws -> EagleScenario {
        guard let story = try? JSONDecoder().decode(EagleScenario.self, from: data),
              let input = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
              input.isEqual(try JSONSerialization.jsonObject(with: JSONEncoder().encode(story))),
              story.valid(on: map, paths: evidence.paths) else { throw HarnessError.invalid }
        return story
    }
}
