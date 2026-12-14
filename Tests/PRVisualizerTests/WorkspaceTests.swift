import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct WorkspaceTests {
    @Test func previewHasGroundedFilesAndNoAutomaticGeneration() {
        let state = Workspace(defaults: UserDefaults(suiteName: UUID().uuidString)!)
        state.refresh()
        #expect(state.isSample && !state.pulls.isEmpty)
        for pull in state.pulls {
            state.select(pull)
            for mode in VisualMode.allCases {
                state.mode = mode
                #expect(!state.generating && state.generated == nil)
                #expect(state.visual?.steps.isEmpty == false)
                let paths = Set(state.files.map(\.path))
                #expect(paths.isSuperset(of: state.visual?.steps.flatMap(\.files) ?? []))
            }
        }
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

    @Test func accountChangeRequiresReconnectBeforePullLookup() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = Workspace(defaults: defaults) { _ in
            GitHubClient { endpoint in
                #expect(endpoint == "user")
                return Data(#"{"login":"other"}"#.utf8)
            }
        }
        state.configure(.cli, login: "expected", repositories: ["org/repo"])
        for _ in 0..<100 where state.refreshing { try await Task.sleep(for: .milliseconds(10)) }
        #expect(state.inboxError?.contains("account changed") == true)
        #expect(state.pulls.isEmpty && state.files.isEmpty)
    }
}
