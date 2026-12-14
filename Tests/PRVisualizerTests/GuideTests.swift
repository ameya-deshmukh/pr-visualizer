import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct GuideTests {
    @Test func browsingExamplesIsIsolatedFromSavedAccountsAndPreferences() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("cli", forKey: "connection")
        defaults.set("real-login", forKey: "login")
        defaults.set(["private/project"], forKey: "repositories")
        defaults.set("claude", forKey: "harness")
        let saved = defaults.dictionaryRepresentation() as NSDictionary
        let samples = Workspace(defaults: defaults, examplesOnly: true) { _ in
            Issue.record("Examples must not create a GitHub connection")
            return GitHubClient { _ in throw CancellationError() }
        }

        samples.refresh()
        samples.configure(.cli, login: "unexpected")
        #expect(samples.isSample && samples.account.isEmpty && samples.repositories.isEmpty)
        #expect(samples.pulls == Demo.pulls)
        for pull in samples.pulls {
            samples.select(pull)
            for style in VisualMode.allCases {
                samples.mode = style
                #expect(samples.visual != nil && samples.generated == nil && !samples.generating)
                #expect(samples.mergeTarget == nil)
            }
        }
        samples.harness = .claude
        samples.harness = .codex
        samples.stop()
        #expect(saved == defaults.dictionaryRepresentation() as NSDictionary)
    }

    @Test func diagnosticsHaveALimitedFormat() {
        let text = SetupReport(github: true, codex: false, claude: true).text
        let lines = text.components(separatedBy: "\n")
        #expect(lines.count == 5)
        #expect(lines.first?.hasPrefix("PR Visualizer ") == true)
        #expect(lines[1].hasPrefix("macOS "))
        #expect(lines.suffix(3) == ["GitHub CLI found", "Codex CLI missing", "Claude Code found"])
        #expect(!text.contains("/") && !text.contains("@"))
    }
}
