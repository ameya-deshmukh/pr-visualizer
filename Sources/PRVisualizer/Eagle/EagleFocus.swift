import PRCore

/// What the reviewer pointed at, independent of the playback cursor.
enum EagleTarget: Hashable {
    case component(Int)
    case part(Int)
    case operation(EagleTrace.Point)
    case step(Int)
}

struct EagleFocus {
    let target: EagleTarget
    let selection: DiagramSelection
    let before, after: String
    let isIdle: Bool

    init(_ target: EagleTarget, story: EagleScenario, map: RepositoryMap, trace: EagleTrace) {
        self.target = target
        let steps = story.before + story.after
        let nodes = map.components
        let title, detail: String
        let paths: Set<String>
        let visits: [EagleTrace.Point]

        func role(_ part: Int) -> String {
            let item = trace.parts[part]
            return "\(item.name) · \(item.role)" + (item.symbol.isEmpty ? "" : " Symbol: \(item.symbol)")
        }

        switch target {
        case .component(let node):
            title = nodes[node].name
            visits = trace.points.filter { $0.node == node }
            let members = trace.members(of: node)
            paths = Set(members.map { trace.parts[$0].file })
            detail = members.isEmpty
                ? "This component is on the map but neither run visits it. The scenario files are background only."
                : "Component \(title). " + members.map(role).joined(separator: " ")
        case .part(let part):
            title = trace.parts[part].name
            visits = trace.points.filter { $0.hop.part == part }
            paths = [trace.parts[part].file]
            detail = "Part \(role(part))"
        case .operation(let point):
            let hop = point.hop
            let run = point.after ? "After" : "Before"
            title = "\(trace.parts[hop.part].name) · \(hop.operation) · \(run)"
            visits = trace.points.filter { $0.hop.part == hop.part && $0.hop.operation == hop.operation }
            paths = [trace.parts[hop.part].file]
            func neighbor(_ offset: Int) -> String {
                guard let item = trace.adjacent(to: point, by: offset) else { return "run boundary" }
                return "\(trace.parts[item.hop.part].name).\(item.hop.operation) → \(item.hop.value)"
            }
            detail = """
            \(run), step \(point.step + 1 - (point.after ? story.before.count : 0)), operation \(point.offset + 1).
            \(nodes[point.node].name) · \(steps[point.step].action). \(role(hop.part))
            Previous: \(neighbor(-1)). Selected: \(hop.operation) → \(hop.value). Next: \(neighbor(1)).
            """
        case .step(let index):
            let step = steps[index]
            let isAfter = index >= story.before.count
            title = "\(isAfter ? "After" : "Before") · \(step.action)"
            visits = trace.points.filter { $0.node == step.node }
            paths = Set(step.route.map { trace.parts[$0.part].file })
            detail = "\(title), step \(index + 1 - (isAfter ? story.before.count : 0)) at \(nodes[step.node].name). \(step.detail)"
        }

        func summary(after: Bool) -> String {
            let run = visits.filter { $0.after == after }
            guard let last = run.last else { return "Not visited" }
            switch target {
            case .component: return steps[last.step].action
            case .step(let index):
                return steps[(index >= story.before.count) == after ? index : last.step].action
            case .part: return "\(last.hop.operation) → \(last.hop.value)"
            case .operation(let point): return point.after == after ? point.hop.value : last.hop.value
            }
        }
        isIdle = visits.isEmpty
        before = summary(after: false)
        after = summary(after: true)
        let context = "\(detail)\nBefore: \(before)\nAfter: \(after)"
        let focus = story.focus(title, map: map, action: context)
        selection = DiagramSelection(text: title, context: focus.context,
                                     files: paths.isEmpty ? story.files : story.files.filter(paths.contains))
    }
}

extension DiagramQuestions {
    /// Keep model-provided names in the selection, out of the reviewer's instructions.
    var deepDive: String {
        if !turns.isEmpty {
            return "Show me an edge case that would change the outcome. What would I check in the patch to verify it?"
        }
        if eagleFocus?.isIdle == true {
            return "Neither run visits this component. What can the patch tell us about its role, and what would we need to see to know more?"
        }
        switch eagleFocus?.target {
        case .component, .part:
            return "What is this responsible for? Walk one concrete input through Before and After and show me where the code changes the outcome."
        case .operation:
            return "Trace one value into and out of this operation. What does the next step depend on, and what changed in the patch?"
        case .step:
            return "What triggers this step and what happens next? Use one example to explain the difference between Before and After."
        case nil:
            return "Explain this in plain language. Use a concrete example from the patch and show how the outcome changes."
        }
    }

    func toggleDeepDive() {
        guard selection != nil, !asking else { return }
        if question.isEmpty { question = deepDive }
        else if question == deepDive { question = "" }
    }
}
