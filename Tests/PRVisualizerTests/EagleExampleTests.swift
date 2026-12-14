import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor @Test func eagleExampleShowsOneJobAndTwoOutcomes() {
    let story = EagleExample.story
    let map = EagleExample.map
    #expect(story.valid(on: map, paths: ["session.swift"]))
    #expect(story.before.prefix(2) == story.after.prefix(2))
    #expect(story.before[3] == story.after[3])
    let focus = story.focus("Session pool", map: map, action: story.after[4].action)
    #expect(focus.text == "Session pool")
    #expect(focus.context.contains("Browser reopened"))
    #expect(focus.context.contains("Browser stays closed"))
    #expect(focus.files == story.files)
}
