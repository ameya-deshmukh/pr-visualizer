import Foundation
import PRCore
import Testing
@testable import PRVisualizer

@Test(arguments: [true, false]) func eagleMapKeepsEveryComponentInsideItsPlane(compact: Bool) {
    for count in 1...4 {
        let planes = (0..<count).map { i in
            RepositoryMap.Plane("Layer \(i)", (0..<3).map { .init("Component \(i)-\($0)", .gear) })
        }
        let map = RepositoryMap(planes: planes, origin: .sample)
        for width in [620.0, 830.0, 1040.0] {
            let board = EagleLayout(map: map, width: width, compact: compact)
            #expect(board.boxes.count == map.components.count)
            for group in board.groups {
                #expect(CGRect(x: 0, y: 0, width: width, height: board.height).contains(group.rect))
                for id in group.nodes {
                    #expect(group.rect.contains(board.boxes[id]))
                    for other in board.boxes.indices where other != id {
                        #expect(!board.boxes[id].intersects(board.boxes[other]))
                        #expect(!board.route(from: id, to: other).path.isEmpty)
                    }
                }
            }
        }
    }
}

@Test func eaglePlaysBothRunsWithoutCarryingTheOldTrail() {
    let start = EagleScenario.Step(0, "Start", "In", "A job arrives.")
    let normal = EagleScenario.Step(1, "Open", "Open", "A worker starts.")
    let stop = EagleScenario.Step(2, "Stop", "Stopped", "A worker stops.")
    let story = EagleScenario(title: "Example", setup: "Job", edgeCase: "Late job", change: "Reject",
                              before: [start, normal, normal], after: [start, normal, stop, stop], files: ["job"])
    var player = EaglePlayback()
    player.toggle(in: story)
    player.advance(0.2, in: story)
    let fraction = player.fraction
    player.pause()
    player.advance(0.3, in: story)
    #expect(fraction > 0 && player.fraction == fraction)
    player.seek(2, in: story)
    #expect(player.trail(story) == [0, 1, 1])
    player.toggle(in: story)
    for _ in 0..<13 { player.advance(0.3, in: story) }
    #expect(player.running && player.trail(story) == [0])
    for _ in 0..<80 { player.advance(0.3, in: story) }
    #expect(!player.running && player.finished(story) && player.trail(story) == [0, 1, 2, 2])
    player.toggle(in: story)
    #expect(player.index == 0 && player.running)
}
