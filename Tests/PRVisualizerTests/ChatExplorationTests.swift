import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

private let graph = """
{"title":"Tabs","takeaway":"Protect local edits.","nodes":[
{"kind":"subject","parent":0,"drawing":"tabs","label":"A","relation":"Start","title":"Save","detail":"Send Tuesday.","replies":[1]},
{"kind":"action","parent":1,"drawing":"database","label":"B","relation":"Clean","title":"Accept","detail":"Use Tuesday.","replies":[1]},
{"kind":"outcome","parent":1,"drawing":"document","label":"Draft","relation":"Dirty","title":"Keep","detail":"Use Friday.","replies":[1]}]}
"""

private let trace = """
{"title":"A busy writer","answer":"Preserve the in-progress draft.","steps":[
{"node":0,"title":"Open B","detail":"Open the draft.","value":"B"},
{"node":3,"title":"Keep Friday","detail":"Local edits win.","value":"Friday"},
{"node":0,"title":"Finish","detail":"Send the draft.","value":"Sent"}]}
"""

@Test func pathReusesTheOriginalSceneAndItsSources() throws {
    let map = ChatMap(try ChatDiagram.decode(Data(graph.utf8), count: 1))
    #expect(map.endings == [1, 2])
    #expect(map.indices(ending: 2) == [0, 2])
    #expect(map.route(ending: 2).cards.map(\.parent) == [nil, 0])
    let example = try ChatExample.decode(Data(trace.utf8), allowed: [1, 3])
    let route = map.route(ending: 2, example: example)
    #expect(route.cards.map(\.parent) == [nil, 0, 1])
    #expect(route.cards.map(\.source) == [nil, 2, nil])
    #expect(route.cards.map(\.replies) == [[], [1], []])
    #expect(route.cards[1].scene.drawing == map.scenes[2].drawing)
    #expect(route.cards[1].scene.label == "Friday" && map.scenes[2].label == "Draft")
}

@Test func playbackKeepsAlternativeOutcomesSeparateAndReplaysTheSelectedPath() throws {
    let route = ChatMap(try ChatDiagram.decode(Data(graph.utf8), count: 1)).route()
    #expect(ChatPlayback(route).trail == [0, 1])
    var track = ChatPlayback(route, through: 2)
    #expect(track.finished && track.trail == [0, 2])
    track.toggle()
    #expect(track.running && track.current == 0)
    track.toggle()
    track.advance()
    #expect(!track.running && track.current == 0)
    track.toggle()
    track.advance()
    #expect(track.finished && !track.running && track.current == 2)
    track.seek(-5)
    #expect(track.current == 0)
    track.seek(9)
    #expect(track.current == 2)
}

@Test @MainActor func examplesRespectTheSnapshotAndCancelWithThePanel() async throws {
    let suite = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let stub = """
    input=$(cat)
    case "$input" in
      *"Draw one explanatory diagram"*"later reply"*) printf '%s' '\(graph.replacingOccurrences(of: "[1]", with: "[1,2]"))' ;;
      *"Draw one explanatory diagram"*) printf '%s' '\(graph)' ;;
      *"exampleQuestion"*)
        case "$input" in *"unsent"*|*"later reply"*|*"break"*) exit 1 ;; esac
        case "$input" in *"Follow up"*"busy writer"*) ;; *"Follow up"*) exit 1 ;; esac
        printf '%s' '\(trace)' ;;
      *) printf '%s' '{"answer":"Local text wins.","files":[]}' ;;
    esac
    """
    let state = Workspace(defaults: defaults, runner: HarnessClient(timeout: .seconds(5), prefixArguments: ["-c", stub]) {
        $0 == .codex ? URL(fileURLWithPath: "/bin/sh") : nil
    })
    state.refresh()
    let chat = state.questions
    func wait() async throws {
        while chat.asking || chat.drawing || chat.picture?.exploration.working == true {
            try await Task.sleep(for: .milliseconds(10))
        }
    }
    chat.select(Demo.sketchbook(for: Demo.pulls[0]).focus("Tabs", area: "After"))
    chat.ask(in: state)
    try await wait()
    chat.visualizeChat(in: state)
    try await wait()
    let view = try #require(chat.picture?.exploration)
    chat.question = "later reply"
    chat.ask(in: state)
    try await wait()
    chat.question = "unsent"
    view.ending = 2
    view.draft = "Try Friday"
    view.ask(in: state)
    try await wait()
    #expect(view.route.isExample && view.examples.count == 1 && chat.question == "unsent")
    view.draft = "Try Friday"
    view.ask(in: state)
    #expect(!view.working && view.examples.count == 1)
    view.draft = "Follow up"
    view.ask(in: state)
    try await wait()
    #expect(view.examples.count == 2 && view.active?.previous == view.examples.first?.id)
    view.draft = "break"
    view.ask(in: state)
    try await wait()
    #expect(view.draft == "break" && view.error != nil && view.examples.count == 2)
    view.ask(in: state)
    chat.select(nil)
    #expect(!view.working && view.error == nil)
    chat.select(chat.recent)
    #expect(chat.picture?.exploration === view)
    let original = try #require(chat.picture)
    let saved = try #require(view.examples.first)
    view.draft = ""
    chat.visualizeChat(in: state)
    try await wait()
    let latest = try #require(chat.picture)
    #expect(chat.pictures.count == 2 && latest.replyCount == 2)
    chat.display(original, example: saved)
    #expect(chat.picture?.replyCount == 1 && view.active?.id == saved.id)
    chat.display(latest)
    #expect(chat.picture?.id == latest.id)
}
