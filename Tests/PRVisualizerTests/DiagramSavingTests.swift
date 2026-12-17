import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct DiagramSavingTests {
    @Test func onlyExplicitlyEnabledPRsSaveCompletedDiagrams() async throws {
        let suite = UUID().uuidString
        let directory = URL.temporaryDirectory.appending(path: suite)
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let archive = DiagramArchive(directory: directory)
        let script = """
            input=$(cat)
            case "$input" in
            *"Draw one explanatory diagram"*) printf '%s' '{"title":"Tabs","takeaway":"Local edits survive.","nodes":[
            {"kind":"subject","parent":0,"drawing":"broadcast","label":"Tue","relation":"Start","title":"Save","detail":"Send Tuesday.","replies":[1]},
            {"kind":"outcome","parent":1,"drawing":"document","label":"Draft","relation":"Dirty","title":"Keep edits","detail":"Skip apply.","replies":[1]}]}';;
            *"Produce a pull request visualization"*) printf '%s' '{"summary":"Sync","steps":[
            {"title":"Update","detail":"Check local changes.","priority":"low","files":["tab.swift"],"dependsOn":[]}]}';;
            *) printf '%s' '{"answer":"The edit stays local.","files":[]}' ;;
            esac
            """
        let runner = HarnessClient(timeout: .seconds(5), prefixArguments: ["-c", script]) { _ in URL(filePath: "/bin/sh") }
        let state = Workspace(defaults: defaults, runner: runner, archive: archive) { _ in
            GitHubClient { path in
                if path == "user" { return Data(#"{"login":"me"}"#.utf8) }
                if path.contains("/files?") {
                    return Data(#"[{"filename":"tab.swift","status":"modified","additions":1,"deletions":0}]"#.utf8)
                }
                let row = """
                    {"number":2,"title":"Sync","user":{"login":"s"},"base":{"ref":"main","sha":"bbbb"},
                    "head":{"ref":"work","sha":"aaaa"},"updated_at":"2026-01-04T00:00:00Z"}
                    """
                return Data((path.contains("/pulls?") ? "[\(row)]" : row).utf8)
            }
        }
        state.configure(.cli, login: "me", repositories: ["org/app"])
        while state.refreshing || state.loadingFiles { try await Task.sleep(for: .milliseconds(10)) }
        let scope = try #require(state.diagramScope)
        state.mode = .eagle
        state.harness = .claude
        let controls = Review(state: state, pull: try #require(state.selected)).controls(illustrated: true)
        #expect(NSHostingView(rootView: controls).fittingSize.width <= 652)
        state.harness = .codex
        state.mode = .flow
        state.generate()
        while state.generating { try await Task.sleep(for: .milliseconds(10)) }
        try #require(state.generated != nil)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        defaults.set(true, forKey: scope.preference)
        state.generate()
        while state.generating { try await Task.sleep(for: .milliseconds(10)) }
        let chat = state.questions
        chat.select(DiagramSelection(text: "Tabs", context: "Updates", files: ["tab.swift"]))
        chat.ask(in: state)
        while chat.asking { try await Task.sleep(for: .milliseconds(10)) }
        let thread = try #require(chat.threadID)
        chat.visualizeChat(in: state)
        while chat.drawing { try await Task.sleep(for: .milliseconds(10)) }
        for _ in 0..<100 {
            if try await archive.list(scope).count == 2 { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let snapshots = try await archive.list(scope)
        #expect(snapshots.map(\.thread) == [thread, nil])
        #expect(snapshots.map(\.kind) == [.details, .review])
        state.configure(nil)
        #expect(state.diagramScope == nil && !state.historyAvailable)
    }
}
