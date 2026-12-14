import Foundation
import Testing
@testable import PRCore

struct GitHubClientTests {
    private let pull = PullRequest(
        repository: "team/app", number: 1, title: "Example", author: "user", base: "main",
        head: "fix", headSHA: "abc", updatedAt: Date(), isDraft: false
    )

    @Test func rejectsInvalidRequestsBeforeTransport() async throws {
        let client = GitHubClient { _ in
            Issue.record("Unexpected transport call")
            return Data()
        }
        #expect(GitHubClient.isValidRepository("org-name/.github"))
        #expect(GitHubClient.isValidRepository("A/user_1.foo"))
        for name in ["", "org", "org/", "a/.", "a/..", "a/b/c", "x/y?sort=a", "a/%2E", "a/{repo}", "a/x\n"] {
            await #expect(throws: GitHubFailure.self) { try await client.openPulls(in: name) }
        }
        await #expect(throws: GitHubFailure.self) { try await client.repositories(page: 0) }
        #expect(throws: GitHubFailure.self) { try GitHubToken.checked("ghp_classic") }
        #expect(throws: GitHubFailure.self) { try GitHubToken.checked("github_pat_a\nHost: other") }
        #expect(try GitHubToken.checked(" github_pat_aB_123\n") == "github_pat_aB_123")
    }

    @Test func repositoryPickerRequestsOnlyTheChosenPage() async throws {
        let client = GitHubClient { path in
            switch path {
            case "user": Data(#"{"login":"octo"}"#.utf8)
            case "user/repos?sort=pushed&per_page=100&page=2":
                Data(#"[{"full_name":"team/app"},{"full_name":"org/project"}]"#.utf8)
            default: throw GitHubFailure("Unexpected endpoint")
            }
        }
        #expect(try await client.login() == "octo")
        let page = try await client.repositories(page: 2)
        #expect(page.names == ["team/app", "org/project"])
        #expect(page.nextPage == nil)
    }

    @Test func profileUsesGitHubAvatarAndKeepsTheVersion() async throws {
        let client = GitHubClient { path in
            #expect(path == "user")
            return Data(#"{"login":"octo","avatar_url":"https://avatars.githubusercontent.com/u/42?v=4"}"#.utf8)
        }
        let profile = try await client.profile()
        #expect(profile.login == "octo")
        #expect(profile.avatarURL?.absoluteString == "https://avatars.githubusercontent.com/u/42?v=4&s=64")
    }

    @Test(arguments: ["http://avatars.githubusercontent.com/u/42", "https://example.org/pic",
                      "https://avatars.githubusercontent.com@other.example/avatar", "file:///photo"])
    func profileIgnoresUntrustedAvatar(_ url: String) async throws {
        let client = GitHubClient { _ in Data(#"{"login":"octo","avatar_url":"\#(url)"}"#.utf8) }
        #expect(try await client.profile().avatarURL == nil)
    }

    @Test func fullPageAdvancesBeforePickerDeduplication() async throws {
        let client = GitHubClient { _ in
            try JSONSerialization.data(withJSONObject: Array(repeating: ["full_name": "team/app"], count: 100))
        }
        let page = try await client.repositories(page: 1)
        #expect(page.nextPage == 2)
    }

    @Test func allOpenPullsIncludingDraftsAndDeletedUsers() async throws {
        let client = GitHubClient { path in
            let prefix = "repos/team/app/pulls?state=open&sort=updated&per_page=100&page="
            let range: ClosedRange<Int>
            switch path {
            case prefix + "1": range = 1...100
            case prefix + "2": range = 100...101  // Reordering between pages.
            default: throw GitHubFailure("Unexpected endpoint")
            }
            let rows = range.map { number in
                """
                {"number":\(number),"title":"Draft","draft":true,"user":null,"base":{"ref":"main"},
                 "head":{"ref":"test","sha":"abc"},"updated_at":"2026-01-01T00:00:00Z","body":null}
                """
            }
            return Data("[\(rows.joined(separator: ","))]".utf8)
        }
        let pulls = try await client.openPulls(in: "team/app")
        #expect(pulls.count == 101)
        #expect(pulls.last?.id == "team/app#101")
        #expect(pulls.first?.isDraft == true)
        #expect(pulls.first?.author == "ghost")
        #expect(pulls.first?.body == "")
    }

    @Test func multiRepoRefreshLimitsConcurrencyAndKeepsStableOrdering() async throws {
        actor Transport {
            var active = 0
            var peak = 0

            func get(_ path: String) async throws -> Data {
                active += 1
                peak = max(active, peak)
                defer { active -= 1 }
                try await Task.sleep(for: .milliseconds(path.contains("slow") ? 50 : 5))
                if path.contains("denied") { throw GitHubFailure("No access") }
                return Data("""
                    [{"number":1,"title":"Example","user":null,"base":{"ref":"main"},
                      "head":{"ref":"test","sha":"abc"},"updated_at":"2026-01-01T00:00:00Z"}]
                    """.utf8)
            }
        }
        let transport = Transport()
        let client = GitHubClient { try await transport.get($0) }
        let result = try await client.openPulls(in: ["org/slow", "org/slow-denied", "org/b", "org/denied", "org/c"])
        #expect(await transport.peak <= 3)
        #expect(result.pulls.map(\.repository) == ["org/slow", "org/b", "org/c"])
        #expect(result.errors == ["org/slow-denied · No access", "org/denied · No access"])
    }

    @Test func readsAllFilePagesAndBoundsPatchBytes() async throws {
        let client = GitHubClient { path in
            let base = "repos/team/app/pulls/1"
            switch path {
            case base + "/files?per_page=100&page=1":
                let large = String(repeating: "🌳", count: 4_000)
                let rows = (1...100).map { index in
                    """
                    {"filename":"\(index)","status":"added","additions":7,"deletions":0,"patch":"\(large)"}
                    """
                }
                return Data("[\(rows.joined(separator: ","))]".utf8)
            case base + "/files?per_page=100&page=2":
                return Data(#"[{"filename":"binary","status":"modified","additions":0,"deletions":0}]"#.utf8)
            case base: return Data(#"{"head":{"ref":"fix","sha":"abc"}}"#.utf8)
            default: throw GitHubFailure("Unexpected endpoint")
            }
        }
        let files = try await client.files(for: pull)
        #expect(files.count == 101)
        #expect(files.first?.patch?.hasSuffix("[patch truncated]") == true)
        #expect(files.compactMap(\.patch).allSatisfy { $0.utf8.count <= 12 * 1024 })
        #expect(files.reduce(0) { $0 + ($1.patch?.utf8.count ?? 0) } <= 96 * 1024)
        #expect(files.last?.path == "binary")
        #expect(files.last?.patch == nil)
    }

    @Test func rejectsDiffFromNewRevision() async {
        let client = GitHubClient { path in
            Data((path.contains("/files?") ? "[]" : #"{"head":{"ref":"fix","sha":"def"}}"#).utf8)
        }
        await #expect(throws: GitHubFailure.self) { try await client.files(for: pull) }
    }

    @Test func malformedResponsesDoNotLeakData() async {
        let client = GitHubClient { _ in Data("private content".utf8) }
        await #expect(throws: GitHubFailure.self) { try await client.login() }
    }
}
