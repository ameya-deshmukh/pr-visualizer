import CryptoKit
import Foundation
import Testing
@testable import PRCore

struct CoverageClientTests {
    private let repository = "ameya-deshmukh/pr-visualizer"
    private let sha = String(repeating: "b", count: 40)
    private var pull: PullRequest {
        .init(repository: repository, number: 2, title: "", author: "dev", base: "main", head: "work",
              headSHA: sha, updatedAt: .now, isDraft: false)
    }

    private var runs: String {
        """
        {"workflow_runs":[{"id":81,"event":"pull_request","run_attempt":3,"path":".github/workflows/macos.yml",
          "conclusion":"success","head_sha":"\(sha)","repository":{"full_name":"\(repository)"},
          "head_repository":{"full_name":"\(repository)"},"pull_requests":[{"number":2,"head":{"sha":"\(sha)"}}]}]}
        """
    }
    private var artifacts: String {
        """
        {"artifacts":[{"name":"pr-coverage-2-3","id":17,"size_in_bytes":400,"expired":false,"digest":"DIGEST",
         "workflow_run":{"id":81,"head_sha":"\(sha)"}}]}
        """
    }

    private func client(_ runs: String, _ artifacts: String) -> GitHubClient {
        GitHubClient { path in
            switch path {
            case "repos/\(repository)/actions/workflows/macos.yml/runs?event=pull_request&head_sha=\(sha)":
                return Data(runs.utf8)
            case "repos/\(repository)/actions/runs/81/artifacts?name=pr-coverage-2-3":
                return Data(artifacts.utf8)
            default:
                throw GitHubFailure("Unexpected request")
            }
        }
    }

    private func archive(_ body: String) async throws -> Data {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data(body.utf8).write(to: folder.appending(path: "coverage.json"))
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.currentDirectoryURL = folder
        zip.arguments = ["-q", "-", "coverage.json"]
        let (data, status) = try await BoundedProcess.run(zip, input: Data(), timeout: .seconds(5), limit: 1_048_576)
        try #require(status == 0)
        return data
    }

    private func fetch(_ bytes: Data) async throws -> PatchCoverage? {
        let digest = "sha256:" + SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let api = client(runs, artifacts.replacingOccurrences(of: "DIGEST", with: digest))
        let file = ChangedFile(path: "Sources/A.swift", status: "added", additions: 2, deletions: 0,
                               patch: "@@ -0,0 +1,2 @@\n+let i = 1\n+let j = 2")
        return try await CoverageClient.load(for: pull, files: [file], client: api) { path in
            #expect(path == "repos/\(repository)/actions/artifacts/17/zip")
            return bytes
        }
    }

    @Test func verifiedArchiveJoinsExactRunAndRevision() async throws {
        let json = """
        {"version":1,"number":2,"run":81,"attempt":3,"repository":"\(repository)","head":"\(sha)",
         "files":{"Sources/A.swift":{"1":3,"2":0}}}
        """
        let report = try await fetch(archive(json))
        #expect(report?.executed == 1 && report?.missedLines["Sources/A.swift"] == [2])
    }

    @Test func oversizedLCOVCountersLeaveOnlyThoseLinesUnknown() async throws {
        let json = """
        {"version":1,"number":2,"run":81,"attempt":3,"repository":"\(repository)","head":"\(sha)",
         "files":{"Sources/A.swift":{"1":18446744073709551613,"2":0},"Sources/B.swift":{"7":18446744073709551614}}}
        """
        let result = try #require(try await fetch(archive(json)))
        #expect(result.executed == 0 && result.unknown == 1)
        #expect(result.missed == 1 && result.missedLines == ["Sources/A.swift": [2]])
    }

    @Test func otherRepositoriesGetUnknownWithoutANetworkCall() async throws {
        let other = PullRequest(repository: "org/other", number: 2, title: "", author: "dev", base: "main",
                                head: "work", headSHA: sha, updatedAt: .now, isDraft: false)
        let api = GitHubClient { _ in throw GitHubFailure("No API request expected") }
        let result = try await CoverageClient.load(for: other, files: [], client: api) { _ in
            throw GitHubFailure("No artifact expected")
        }
        #expect(result == nil)
    }

    @Test func mismatchesAndExpiredEvidenceAvoidDownload() async throws {
        for (from, to) in [("success", "failure"), ("macos.yml", "other.yml"), ("pull_request\"", "push\""),
                           (sha, "old"), ("pr-coverage-2-3", "pr-coverage-2-1"), ("false", "true"),
                           ("400", "2000000"), (repository, "unrelated/repo")] {
            let api = client(runs.replacingOccurrences(of: from, with: to),
                             artifacts.replacingOccurrences(of: from, with: to))
            let report = try await CoverageClient.load(for: pull, files: [], client: api) { _ in
                throw GitHubFailure("No download expected")
            }
            #expect(report == nil)
        }
    }

    @Test func tamperingAndOversizeOutputFailClosed() async throws {
        let large = try await archive(String(repeating: "0", count: 2_100_000))
        await #expect(throws: GitHubFailure.self) {
            try await CoverageClient.load(for: pull, files: [], client: client(runs, artifacts)) { _ in large }
        }
        await #expect(throws: BoundedProcess.Failure.limit) { try await fetch(large) }
    }

    @Test func tokenDownloadUsesAFreshRequestOnlyForTrustedStorage() throws {
        let url = URL(string: "https://results.blob.core.windows.net/report?sig=fixture")
        let request = try #require(ArtifactRedirect.download(url))
        #expect(request.url == url && request.value(forHTTPHeaderField: "Authorization") == nil)
        for host in ["http://a.blob.core.windows.net", "https://user@a.blob.core.windows.net",
                     "https://a.blob.core.windows.net.evil.invalid", "https://other.invalid"] {
            #expect(ArtifactRedirect.download(URL(string: host)) == nil)
        }
    }
}
