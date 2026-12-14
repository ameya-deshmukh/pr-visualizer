import Foundation
import PRCore

struct EaglePlayback: Equatable {
    private(set) var index = 0
    private(set) var fraction = 0.0
    private(set) var running = false
    var speed = 1.0

    func finished(_ story: EagleScenario) -> Bool { index == story.before.count + story.after.count }

    func steps(_ story: EagleScenario) -> [EagleScenario.Step] {
        index < story.before.count ? story.before : story.after
    }

    func position(_ story: EagleScenario) -> Int {
        index < story.before.count ? index : min(index - story.before.count, story.after.count - 1)
    }

    func trail(_ story: EagleScenario) -> [Int] {
        steps(story).prefix(position(story) + 1).map(\.node)
    }

    mutating func seek(_ target: Int, in story: EagleScenario) {
        index = min(max(0, target), story.before.count + story.after.count)
        fraction = 0
        running = false
    }

    mutating func seek(_ point: EagleTrace.Point, in story: EagleScenario) {
        seek(point.step, in: story)
        let count = steps(story)[position(story)].route.count
        fraction = (Double(point.offset) + 0.5) / Double(max(1, count))
    }

    mutating func toggle(in story: EagleScenario) {
        if finished(story) { seek(0, in: story) }
        running.toggle()
    }

    mutating func pause() { running = false }

    mutating func advance(_ seconds: TimeInterval, in story: EagleScenario) {
        guard running else { return }
        let step = steps(story)[position(story)]
        let reading = min(9, max(3.6, Double(step.detail.split(separator: " ").count) * 0.32))
        let duration = max(reading, Double(step.route.count) * 1.95)
        fraction += min(max(0, seconds), 0.3) * speed / duration
        if fraction >= 1 {
            index += 1
            fraction = 0
            if finished(story) { running = false }
        }
    }
}
