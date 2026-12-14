import PRCore

/// A single time axis for the overview, the inside view and each part's history.
struct EagleTrace {
    struct Point: Hashable {
        let step, offset, node: Int
        let after: Bool
        let hop: EagleScenario.Hop
    }

    let points: [Point]
    let parts: [EagleScenario.Part]

    init(_ story: EagleScenario) {
        parts = story.parts
        points = (story.before + story.after).enumerated().flatMap { step, event in
            event.route.enumerated().map { offset, hop in
                Point(step: step, offset: offset, node: event.node, after: step >= story.before.count, hop: hop)
            }
        }
    }

    func current(for player: EaglePlayback) -> Point? {
        let route = points.filter { $0.step == player.index }
        guard !route.isEmpty else { return points.last }
        return route[min(route.count - 1, Int(player.fraction * Double(route.count)))]
    }

    /// The split between the two runs is a reset, never a handoff.
    func adjacent(to point: Point, by delta: Int) -> Point? {
        guard let index = points.firstIndex(of: point) else { return nil }
        let target = index + delta
        guard points.indices.contains(target), points[target].after == point.after else { return nil }
        return points[target]
    }

    func visits(to part: Int, after: Bool) -> [Point] {
        points.filter { $0.hop.part == part && $0.after == after }
    }

    /// Prefer the part that makes the changed decision, even if the run ends at a different caller.
    var comparisonPart: Int? {
        let changed = parts.indices.filter { part in
            let old = visits(to: part, after: false).map(\.hop)
            let new = visits(to: part, after: true).map(\.hop)
            return !old.isEmpty && !new.isEmpty && old != new
        }
        for kind in [EagleScenario.Hop.Kind.stop, .check] {
            if let part = changed.first(where: { id in
                visits(to: id, after: true).contains { $0.hop.kind == kind }
            }) { return part }
        }
        return changed.first
    }

    func members(of node: Int) -> [Int] {
        parts.indices.filter { part in points.contains { $0.node == node && $0.hop.part == part } }
    }

    /// Keep positions stable between the two runs. Reserve space for both ends of the active transfer.
    func visibleParts(at point: Point) -> [Int] {
        let nearby = members(of: point.node)
        let previous = adjacent(to: point, by: -1)?.hop.part
        let next = adjacent(to: point, by: 1)?.hop.part
        var visible: Set<Int> = [point.hop.part]
        if let previous { visible.insert(previous) }
        for part in nearby where visible.count < 3 { visible.insert(part) }
        if visible.count < 3, let next { visible.insert(next) }
        return visible.sorted()
    }

    /// Operations that disappear after a change keep their position and remain inspectable.
    func operations(of part: Int, at point: Point) -> [String] {
        var all: [String] = []
        for item in points where item.hop.part == part && !all.contains(item.hop.operation) {
            all.append(item.hop.operation)
        }
        guard all.count > 4 else { return all }
        let active = [adjacent(to: point, by: -1), point, adjacent(to: point, by: 1)].compactMap {
            $0?.hop.part == part ? $0?.hop.operation : nil
        }
        let used = Set(visits(to: part, after: point.after).map(\.hop.operation))
        var keep = Set(active)
        for name in all where keep.count < 4 && used.contains(name) { keep.insert(name) }
        for name in all where keep.count < 4 { keep.insert(name) }
        return all.filter(keep.contains)
    }

    /// When an actor appears more than once, a click should not rewind the request to its first call.
    func occurrence(part: Int, operation: String? = nil, near current: Point) -> Point? {
        guard let index = points.firstIndex(of: current) else { return nil }
        var best: Point?
        var distance = Int.max
        for (i, item) in points.enumerated() where item.hop.part == part {
            if let operation, operation != item.hop.operation { continue }
            let cost = abs(index - i) + (item.after == current.after ? 0 : points.count)
            if cost < distance { distance = cost; best = item }
        }
        return best
    }
}

extension EaglePlayback {
    func transferProgress(_ story: EagleScenario) -> Double {
        if finished(story) || (!running && fraction == 0) { return 1 }
        let count = steps(story)[position(story)].route.count
        let local = (fraction * Double(max(1, count))).truncatingRemainder(dividingBy: 1)
        return min(1, local / 0.48)
    }

    mutating func move(_ delta: Int, in story: EagleScenario, trace: EagleTrace) {
        if finished(story) {
            if delta < 0, let last = trace.points.last { seek(last, in: story) }
            else { seek(index + delta, in: story) }
            return
        }
        guard let point = trace.current(for: self), let i = trace.points.firstIndex(of: point),
              trace.points.indices.contains(i + delta) else {
            seek(index + delta, in: story)
            return
        }
        seek(trace.points[i + delta], in: story)
    }
}
