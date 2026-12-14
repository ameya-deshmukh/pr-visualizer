import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor struct EagleTraceTests {
    @Test func contextRetainsReturnsAndGroupsOnlyConsecutiveSteps() {
        let story = EagleExample.story
        let path = EagleContext.route(story.after, offset: story.before.count)
        #expect(path.map(\.node) == [0, 2, 6, 5, 6])
        #expect(path.map(\.id) == [6, 7, 8, 9, 10])
    }
    @Test func preciseSeekingAcrossBothRuns() throws {
        let story = EagleExample.story
        let trace = EagleTrace(story)
        var player = EaglePlayback()
        for (i, point) in trace.points.enumerated() {
            #expect(trace.current(for: player) == point)
            let actors = trace.visibleParts(at: point)
            #expect(actors.count <= 3 && actors.contains(point.hop.part))
            #expect(trace.operations(of: point.hop.part, at: point).contains(point.hop.operation))
            let previous = trace.adjacent(to: point, by: -1)
            if let previous {
                #expect(actors.contains(previous.hop.part))
                #expect(trace.operations(of: previous.hop.part, at: point).contains(previous.hop.operation))
            } else {
                #expect(i == 0 || (point.step == story.before.count && point.offset == 0))
            }
            player.move(1, in: story, trace: trace)
        }
        #expect(player.finished(story))
        for point in trace.points.reversed() {
            player.move(-1, in: story, trace: trace)
            #expect(trace.current(for: player) == point)
            #expect(player.transferProgress(story) == 1)
        }
    }

    @Test func selectingAPartStaysInTheNearestExchangeOfTheCurrentRun() throws {
        let trace = EagleTrace(EagleExample.story)
        let rejection = try #require(trace.points.first { $0.hop.kind == .stop })
        #expect(trace.occurrence(part: 4, near: rejection) == rejection)
        #expect(trace.occurrence(part: 3, near: rejection)?.hop.operation == "return error")
        #expect(trace.occurrence(part: 5, near: rejection)?.hop.operation == "exit")
        #expect(trace.occurrence(part: 5, operation: "start process", near: rejection)?.after == false)
    }

    @Test func lateJobNeverReachesTheLauncherAfterShutdown() throws {
        let trace = EagleTrace(EagleExample.story)
        #expect(trace.comparisonPart == 4)
        #expect(trace.members(of: 6) == [3, 4, 5])
        let before = trace.visits(to: 5, after: false).map(\.hop.operation)
        let after = trace.visits(to: 5, after: true).map(\.hop.operation)
        #expect(before == ["exit", "start process", "ready"])
        #expect(after == ["exit"])
        let stop = try #require(trace.points.first { $0.hop.kind == .stop })
        #expect(trace.adjacent(to: stop, by: 1)?.hop.part == 3)
        #expect(trace.adjacent(to: stop, by: -1)?.hop.operation == "admit request")
    }

    @Test func partQuestionsIncludeTheActualSequenceAndCiteOnlyItsFile() {
        let story = EagleExample.story
        let focus = story.focus("Browser backend", map: EagleExample.map, action: "reject", part: 4)
        #expect(focus.context.contains("Browser backend.reject → SessionClosed"))
        #expect(focus.context.contains("Chromium.start process → new browser"))
        #expect(focus.files == [story.parts[4].file])
    }
}
