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
        before = summary(after: false)
        after = summary(after: true)
        let context = "\(detail)\nBefore: \(before)\nAfter: \(after)"
        let focus = story.focus(title, map: map, action: context)
        selection = DiagramSelection(text: title, context: focus.context,
                                     files: paths.isEmpty ? story.files : story.files.filter(paths.contains))
    }
}
