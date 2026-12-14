import Foundation

/// A narrated simulation of one input through the same system on both sides of the patch.
public struct EagleScenario: Codable, Hashable, Sendable {
    public struct Step: Codable, Hashable, Sendable {
        public let node: Int
        public let action, signal, detail: String
        public let route: [Hop]

        public init(_ node: Int, _ action: String, _ signal: String, _ detail: String, _ route: [Hop] = []) {
            self.node = node
            self.action = action
            self.signal = signal
            self.detail = detail
            self.route = route
        }
    }

    public let title, setup, edgeCase, change: String
    public let before, after: [Step]
    public let files: [String]
    public let parts: [Part]

    public init(title: String, setup: String, edgeCase: String, change: String,
                before: [Step], after: [Step], files: [String], parts: [Part] = []) {
        self.title = title
        self.setup = setup
        self.edgeCase = edgeCase
        self.change = change
        self.before = before
        self.after = after
        self.files = files
        self.parts = parts
    }

    func valid(on map: RepositoryMap, paths: Set<String>) -> Bool {
        let indices = map.components.indices
        return map.isValid && title.isVisualText(limit: 86) && setup.isVisualText(limit: 180) &&
            edgeCase.isVisualText(limit: 170) && change.isVisualText(limit: 210) &&
            (1...8).contains(files.count) && Set(files).count == files.count && paths.isSuperset(of: files) &&
            (3...6).contains(before.count) && (3...6).contains(after.count) &&
            before.first?.node == after.first?.node && before != after &&
            (parts.isEmpty ? (before + after).allSatisfy { $0.route.isEmpty } : validRoutes()) &&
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
        The viewer zooms inside each map node. Build ONE shared parts list for BOTH runs. Identify
        2 to 12 collaborating units, ordered by first use: classes, actors, queues, state owners,
        specific functions or distinct stages of one function. Split a big subsystem into its
        constituents, even when everything happens inside a single file or a single map node.
        Each part needs a unique name (max 36), role (what it owns and why, max 160), file (one
        exact path from files), and symbol (one exact identifier from that patch, or "" if absent).
        Each step's route is 1 to 5 ordered hops INSIDE that event. part is a zero-based INDEX into
        parts, independent of node. operation (max 32) names a precise method or decision, value
        (max 36) shows its input, message or changed state, kind is call, send, check, write, reply
        or stop. Example for one event: receive work, inspect closed flag, then reject the caller.
        Use 2 to 4 hops for important events. Trace ownership, queue handoffs, guards and returns.
        Aim for 8 to 14 hops per run. Reuse part indices and exact operation names across runs when
        they represent the same thing. Show the point of divergence. Do not send work through a
        component if the request was stopped earlier. Use conceptual stages if evidence is thin
        and label assumptions in role. Never invent code identifiers or hidden calls.
        The fixed map is inferred from filenames. Use its nodes as visual landmarks, never as evidence
        of actual calls. Reuse the nearest relevant node if a new subsystem is absent. Keep unrelated
        components idle. Cite 1 to 8 exact changed paths in files. Do not claim to run the code.
        """, focus: HarnessInput.jsonLine(["map": nodes]))
    }

    var schema: String {
        let ids = map.components.indices.map(String.init).joined(separator: ",")
        let kinds = EagleScenario.Hop.Kind.allCases.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
        let route = """
        {"type":"array","items":{"type":"object","additionalProperties":false,
         "required":["part","operation","value","kind"],"properties":{
         "part":{"type":"integer"},"operation":{"type":"string"},"value":{"type":"string"},
         "kind":{"type":"string","enum":[\(kinds)]}}}}
        """
        let run = """
        {"type":"array","items":{"type":"object","additionalProperties":false,
         "required":["node","action","signal","detail","route"],"properties":{
         "node":{"type":"integer","enum":[\(ids)]},"action":{"type":"string"},
         "signal":{"type":"string"},"detail":{"type":"string"},"route":\(route)}}}
        """
        return """
        {"type":"object","additionalProperties":false,
         "required":["title","setup","edgeCase","change","before","after","files","parts"],
         "properties":{"title":{"type":"string"},"setup":{"type":"string"},"edgeCase":{"type":"string"},
         "change":{"type":"string"},"before":\(run),"after":\(run),
         "parts":{"type":"array","items":{"type":"object","additionalProperties":false,
          "required":["name","role","file","symbol"],"properties":{"name":{"type":"string"},
          "role":{"type":"string"},"file":{"type":"string"},"symbol":{"type":"string"}}}},
         "files":{"type":"array","items":{"type":"string"}}}}
        """
    }

    func decode(_ data: Data) throws -> EagleScenario {
        guard let story = try? JSONDecoder().decode(EagleScenario.self, from: data),
              let input = try? JSONSerialization.jsonObject(with: data) as? NSDictionary,
              input.isEqual(try JSONSerialization.jsonObject(with: JSONEncoder().encode(story))),
              !story.parts.isEmpty, story.valid(on: map, paths: evidence.paths) else { throw HarnessError.invalid }
        return story
    }
}
