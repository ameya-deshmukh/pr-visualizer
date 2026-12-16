import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct WorkspaceTests {
    @Test func renamedPilotPreservesAccountAndOtherRepositories() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(GitHubSource.cli.rawValue, forKey: "connection")
        defaults.set("someone", forKey: "login")
        let old = "ameya-deshmukh/PR-Visualizer"
        let other = "another/pr-visualizer"
        for names in [[old, other], [other, old, CoverageClient.pilot], [other]] {
            defaults.set(names, forKey: "repositories")
            let expected = names.contains(old) ? [CoverageClient.pilot, other] : [other]
            let state = Workspace(defaults: defaults)
            #expect(state.account == "someone" && state.source == .cli)
            #expect(state.repositories == expected)
            #expect(defaults.stringArray(forKey: "repositories") == expected)
            #expect(!state.refreshing)
        }
    }

    @Test func previewHasGroundedFilesAndNoAutomaticGeneration() {
        let state = Workspace(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        state.refresh()
        #expect(state.isSample && !state.pulls.isEmpty)
        #expect(state.mode == .sketchbook)
        for pull in state.pulls {
            state.select(pull)
            for mode in VisualMode.allCases {
                state.mode = mode
                #expect(!state.generating && state.generated == nil)
                let paths = Set(state.files.map(\.path))
                switch state.visual {
                case .eagle(let map, let story):
                    #expect(mode == .eagle && map == state.repositoryMap)
                    #expect(story.valid(on: map, paths: paths))
                case .sketchbook(let story):
                    #expect(mode == .sketchbook)
                    #expect(paths.isSuperset(of: story.files))
                case .steps(let visual):
                    #expect(mode != .sketchbook && !visual.steps.isEmpty)
                    #expect(paths.isSuperset(of: visual.steps.flatMap(\.files)))
                case nil:
                    Issue.record("Missing sample for \(mode)")
                }
            }
        }
    }

    @Test func sketchNavigationStaysInTheInboxAndNeverGenerates() {
        let state = Workspace(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        state.refresh()
        state.moveSelection(by: -1)
        #expect(state.selected == state.pulls.first)
        state.moveSelection(by: 1)
        #expect(state.selected == state.pulls[1])
        #expect(state.files == Demo.files(for: state.pulls[1]))
        #expect(state.mode == .sketchbook && !state.generating && state.generated == nil)
    }

    @Test func disconnectIgnoresPendingResponses() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = Workspace(defaults: defaults) { _ in
            GitHubClient { _ in
                try? await Task.sleep(for: .milliseconds(50))
                return Data(#"{"login":"someone"}"#.utf8)
            }
        }
        state.configure(.cli, login: "someone", repositories: ["org/repo"])
        #expect(state.refreshing)
        #expect(Workspace(defaults: defaults).repositories == ["org/repo"])
        await Task.yield()
        state.configure(nil)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!state.refreshing && state.inboxError == nil)
        #expect(state.selected == Demo.pulls.first)
        #expect(Workspace(defaults: defaults).isSample)
    }

    @Test func avatarFollowsTheConnectedAccountWithoutRequiringRepositories() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = Workspace(defaults: defaults) { _ in
            GitHubClient { endpoint in
                #expect(endpoint == "user")
                return Data(#"{"login":"owner","avatar_url":"https://avatars.githubusercontent.com/u/1"}"#.utf8)
            }
        }
        state.configure(.cli, login: "owner")
        for _ in 0..<100 where state.refreshing { try await Task.sleep(for: .milliseconds(10)) }
        #expect(state.avatarURL?.path == "/u/1")
        state.configure(nil)
        #expect(state.avatarURL == nil)
    }

    @Test func accountChangeRequiresReconnectBeforePullLookup() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = Workspace(defaults: defaults) { _ in
            GitHubClient { endpoint in
                #expect(endpoint == "user")
                return Data(#"{"login":"other","avatar_url":"https://avatars.githubusercontent.com/u/2"}"#.utf8)
            }
        }
        state.configure(.cli, login: "expected", repositories: ["org/repo"])
        for _ in 0..<100 where state.refreshing { try await Task.sleep(for: .milliseconds(10)) }
        #expect(state.inboxError?.contains("account changed") == true)
        #expect(state.avatarURL == nil)
        #expect(state.pulls.isEmpty && state.files.isEmpty)
    }
}
