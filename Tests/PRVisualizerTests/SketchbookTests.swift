import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@Test func sampleSketchesFollowTheHarnessContract() throws {
    for pull in Demo.pulls {
        let story = Demo.sketchbook(for: pull)
        let data = try JSONEncoder().encode(story)
        #expect(try Sketchbook.decode(data, paths: Set(Demo.files(for: pull).map(\.path))) == story)
    }
}

@Test func playbackPausesResumesAndReplays() {
    let start = Date(timeIntervalSince1970: 1234)
    var clock = SketchPlayback.playing(since: start)
    clock.toggle(at: start.addingTimeInterval(2))
    #expect(!clock.running && clock.elapsed(at: start.addingTimeInterval(50)) == 2)
    clock.toggle(at: start.addingTimeInterval(50))
    #expect(clock.running && clock.elapsed(at: start.addingTimeInterval(51)) == 3)
    #expect(clock.elapsed(at: start.addingTimeInterval(60)) == SketchPlayback.duration)
    clock = .finished
    clock.toggle(at: start)
    #expect(clock.elapsed(at: start) == 0)
}
