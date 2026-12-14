import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor struct RepositoryMapsTests {
    @Test func offlineStoriesUseOneMapPerRepository() {
        for pull in Demo.pulls {
            let map = Demo.eagleMap(for: pull)
            let story = Demo.eagleStory(for: pull)
            let files = Demo.files(for: pull)
            #expect(story.valid(on: map, paths: Set(files.map(\.path))))
            #expect(story.validRoutes())
            #expect(story.parts.allSatisfy { $0.excerpt(in: files)?.match != nil })
            for other in Demo.pulls {
                #expect((map == Demo.eagleMap(for: other)) == (other.repository == pull.repository))
            }
        }
    }

    @Test func mapSurvivesRelaunchAndFailedRefreshUntilRemoved() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let maps = RepositoryMaps(defaults: defaults)
        let repo = "paperplane/editor"
        let github = GitHubClient { path in
            if path.contains("git/trees") {
                return Data(#"{"truncated":false,"tree":[{"type":"blob","path":"secret/worker.swift"}]}"#.utf8)
            }
            if path.contains("/files?") { return Data("[]".utf8) }
            return Data(#"{"head":{"ref":"feat/draft-sync","sha":"f5dc842"}}"#.utf8)
        }
        defaults.set(GitHubSource.cli.rawValue, forKey: "connection")
        defaults.set("alice", forKey: "login")
        defaults.set([repo], forKey: "repositories")
        let state = Workspace(defaults: defaults) { _ in github }
        state.select(Demo.pulls[0])
        #expect(state.repositoryMap == nil)
        state.rebuildMap()
        for _ in 0..<100 where state.generating { try await Task.sleep(for: .milliseconds(10)) }
        let saved = try #require(state.repositoryMap)
        #expect(saved.origin == .repository)
        #expect(!String(describing: defaults.persistentDomain(forName: suite)).contains("secret/"))
        #expect(maps.read(repo.uppercased(), account: "Alice") == saved)
        #expect(maps.read(repo, account: "bob") == nil)
        #expect(maps.read("paperplane/api", account: "alice") == nil)
        let next = Workspace(defaults: defaults) { _ in GitHubClient { _ in throw CancellationError() } }
        next.select(Demo.pulls[1])
        #expect(next.repositoryMap == saved)
        next.rebuildMap()
        for _ in 0..<100 where next.generating { try await Task.sleep(for: .milliseconds(10)) }
        #expect(next.generationError != nil && next.repositoryMap == saved)
        next.configure(nil)
        #expect(maps.read(repo, account: "alice") == nil)
        state.stop()
    }

    @Test func changingPRCancelsAnInFlightRebuild() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(GitHubSource.cli.rawValue, forKey: "connection")
        defaults.set("alice", forKey: "login")
        let state = Workspace(defaults: defaults) { _ in
            GitHubClient { _ in
                try? await Task.sleep(for: .milliseconds(30))
                return Data(#"{"truncated":false,"tree":[]}"#.utf8)
            }
        }
        state.select(Demo.pulls[0])
        state.rebuildMap()
        await Task.yield()
        state.select(nil)
        try await Task.sleep(for: .milliseconds(60))
        #expect(!state.buildingMap && !state.generating && state.repositoryMap == nil)
        #expect(RepositoryMaps(defaults: defaults).read("paperplane/editor", account: "alice") == nil)
    }
}
