import CryptoKit
import Foundation

package enum CoverageClient {
    private static let pilot = "ameya-deshmukh/pr-visualizer"
    private static let archiveLimit = 1_048_576
    private static let unavailable = GitHubFailure("Coverage unavailable. Check the workflow and Actions read access.")

    package static func load(for pull: PullRequest, files: [ChangedFile],
                             source: GitHubSource) async throws -> PatchCoverage? {
        do {
            return try await load(for: pull, files: files, client: GitHubClient(source: source)) { path in
                try await archive(path, source: source)
            }
        } catch {
            try Task.checkCancellation()
            // Redirect URLs can contain temporary credentials.
            throw unavailable
        }
    }

    static func load(for pull: PullRequest, files: [ChangedFile], client: GitHubClient,
                     download: @Sendable (String) async throws -> Data) async throws -> PatchCoverage? {
        guard pull.repository == pilot, pull.number > 0,
              pull.headSHA.wholeMatch(of: /[0-9a-f]{40}/) != nil else { return nil }
        let actions = "repos/\(pilot)/actions"
        let runs: Runs = try await client.decode(
            "\(actions)/workflows/macos.yml/runs?event=pull_request&head_sha=\(pull.headSHA)"
        )
        let latest = runs.workflowRuns.first {
            $0.pullRequests.contains { $0.number == pull.number && $0.head.sha == pull.headSHA }
        }
        guard let run = latest, run.path == ".github/workflows/macos.yml", run.event == "pull_request",
              run.conclusion == "success", run.repository.fullName == pilot, run.headRepository?.fullName == pilot,
              run.headSha == pull.headSHA, run.id > 0, run.runAttempt > 0 else { return nil }

        let name = "pr-coverage-\(pull.number)-\(run.runAttempt)"
        let response: Artifacts = try await client.decode("\(actions)/runs/\(run.id)/artifacts?name=\(name)")
        guard let artifact = response.artifacts.first(where: { $0.name == name }),
              artifact.id > 0, !artifact.expired, (1...archiveLimit).contains(artifact.sizeInBytes),
              artifact.workflowRun?.id == run.id, artifact.workflowRun?.headSha == pull.headSHA,
              let digest = artifact.digest else { return nil }

        let bytes = try await download("\(actions)/artifacts/\(artifact.id)/zip")
        try Task.checkCancellation()
        guard bytes.count <= archiveLimit, bytes.starts(with: [0x50, 0x4b, 0x03, 0x04]),
              digest == "sha256:" + SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined()
        else { throw unavailable }

        // Stream a single member to stdout. Never extract files from the artifact onto disk.
        let reader = Process()
        reader.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        reader.arguments = ["-xOf", "-", "coverage.json"]
        reader.environment = [:]
        let (report, status) = try await BoundedProcess.run(reader, input: bytes, timeout: .seconds(5),
                                                            limit: 2 * archiveLimit)
        guard status == 0 else { throw unavailable }
        return try PatchCoverage(report: report, pull: pull, files: files, run: run.id, attempt: run.runAttempt)
    }

    private static func archive(_ path: String, source: GitHubSource) async throws -> Data {
        if source == .cli {
            let process = try GitHubCLI.command(path)
            let (bytes, status) = try await BoundedProcess.run(process, input: Data(), timeout: .seconds(30),
                                                               limit: archiveLimit)
            guard status == 0 else { throw unavailable }
            return bytes
        }

        guard let url = URL(string: "https://api.github.com/\(path)") else { throw unavailable }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.timeoutIntervalForResource = 30
        let session = URLSession(configuration: config, delegate: ArtifactRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(try GitHubToken.checked(GitHubToken.read()))", forHTTPHeaderField: "Authorization")
        request.setValue("PR-Visualizer", forHTTPHeaderField: "User-Agent")
        try Task.checkCancellation()
        let (stream, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.expectedContentLength <= archiveLimit else { throw unavailable }
        var bytes = Data()
        for try await byte in stream {
            guard bytes.count < archiveLimit else { throw unavailable }
            bytes.append(byte)
        }
        return bytes
    }
}

final class ArtifactRedirect: NSObject, URLSessionTaskDelegate {
    static func download(_ url: URL?) -> URLRequest? {
        guard let url, url.scheme == "https", url.user == nil, url.password == nil, url.port == nil,
              let host = url.host, host.hasSuffix(".blob.core.windows.net") ||
                host.hasSuffix(".actions.githubusercontent.com") else { return nil }
        return URLRequest(url: url)
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
    ) async -> URLRequest? {
        guard response.url?.host == "api.github.com" else { return nil }
        return Self.download(request.url)
    }
}

private struct Runs: Decodable {
    struct Repository: Decodable { let fullName: String }
    struct Head: Decodable { let sha: String }
    struct PR: Decodable { let number: Int; let head: Head }
    struct Run: Decodable {
        let id, runAttempt: Int
        let path, event, headSha: String
        let conclusion: String?
        let repository: Repository
        let headRepository: Repository?
        let pullRequests: [PR]
    }
    let workflowRuns: [Run]
}

private struct Artifacts: Decodable {
    struct Run: Decodable { let id: Int; let headSha: String }
    struct Artifact: Decodable {
        let id, sizeInBytes: Int
        let name: String
        let expired: Bool
        let digest: String?
        let workflowRun: Run?
    }
    let artifacts: [Artifact]
}
