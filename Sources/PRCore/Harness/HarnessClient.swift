import Darwin
import Foundation

public struct HarnessClient: Sendable {
    private let executable: @Sendable (Harness) -> URL?
    private let timeout: Duration

    public init() {
        self.init(resolve: Self.find)
    }

    init(timeout: Duration = .seconds(180), resolve: @escaping @Sendable (Harness) -> URL?) {
        self.executable = resolve
        self.timeout = timeout
    }

    public func isAvailable(_ harness: Harness) async -> Bool {
        executable(harness) != nil
    }

    private static func find(_ harness: Harness) -> URL? {
        let search = ExecutableSearch.path + [ExecutableSearch.localBin] + ExecutableSearch.homebrew
        return ExecutableSearch.find(harness.rawValue, in: search + [
            "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS",
            "/Applications/Codex.app/Contents/Resources"
        ])
    }

    public func generate(pull: PullRequest, files: [ChangedFile], mode: VisualMode,
                         harness: Harness) async throws -> VisualResult {
        let prompt = try VisualizationPrompt(pull: pull, files: files, mode: mode)
        let output = try await request(harness, input: prompt.input, schema: prompt.schema)
        return try prompt.decode(output, for: harness)
    }

    public func scenario(on map: RepositoryMap, pull: PullRequest, files: [ChangedFile],
                         harness: Harness) async throws -> EagleScenario {
        let prompt = try EaglePrompt(map: map, pull: pull, files: files)
        let output = try await request(harness, input: prompt.evidence.data, schema: prompt.schema)
        return try prompt.decode(harness.structuredOutput(output))
    }

    public func explain(_ selection: DiagramSelection, question: String, history: [DiagramTurn] = [], images: [ChatImage] = [],
                        pull: PullRequest, files: [ChangedFile], harness: Harness) async throws -> Explanation {
        guard images.isEmpty || harness == .codex else { throw ChatImageError.unsupported }
        guard images.count <= ChatImage.limit else { throw ChatImageError.tooMany }
        let evidence = try selection.evidence(question: question, history: history, imageCount: images.count,
                                               pull: pull, files: files)
        let output = try await request(harness, input: evidence.data, schema: Explanation.schema, images: images)
        return try Explanation.decode(harness.structuredOutput(output), paths: evidence.paths)
    }

    private func request(_ harness: Harness, input: Data, schema: String, images: [ChatImage] = []) async throws -> Data {
        try Task.checkCancellation()
        guard let binary = executable(harness) else { throw HarnessError.missing(harness) }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let process = Process()
        process.executableURL = binary
        process.currentDirectoryURL = folder
        process.arguments = try arguments(harness, in: folder, schema: schema, images: images)
        let env = ProcessInfo.processInfo.environment
        let keys = ["HOME", "TMPDIR", "LANG", "USER", "LOGNAME",
                    harness == .codex ? "CODEX_HOME" : "CLAUDE_CONFIG_DIR"]
        process.environment = env.filter { keys.contains($0.key) }
        process.environment?["PATH"] = binary.deletingLastPathComponent().path +
            ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

        do {
            let (output, succeeded) = try await run(process, input: input)
            try Task.checkCancellation()
            guard succeeded else { throw HarnessError.exitFailure(for: harness, output: output) }
            return output
        } catch let error as HarnessError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw HarnessError.failed(harness)
        }
    }

    private func arguments(_ harness: Harness, in folder: URL, schema: String, images: [ChatImage]) throws -> [String] {
        switch harness {
        case .codex:
            let schemaFile = folder.appending(path: "schema.json")
            try schema.write(to: schemaFile, atomically: true, encoding: .utf8)
            var attachments: [String] = []
            for (index, image) in images.enumerated() {
                try Task.checkCancellation()
                let file = folder.appending(path: "image-\(index + 1).png")
                guard FileManager.default.createFile(atPath: file.path, contents: image.png,
                                                     attributes: [.posixPermissions: 0o600])
                else { throw ChatImageError.staging }
                attachments += ["--image", file.lastPathComponent]
            }
            let disabled = ["shell_tool", "shell_snapshot", "apps", "hooks", "plugins", "multi_agent",
                            "browser_use", "computer_use", "in_app_browser", "js_repl", "image_generation",
                            "view_image", "code_mode_host", "goals", "default_mode_request_user_input",
                            "defer_async_user_messaging", "memories"]
            return ["--no-daemon", "exec", "--ephemeral", "-c", "approval_policy=\"never\"",
                    "--ignore-user-config", "--sandbox", "read-only", "--skip-git-repo-check",
                    "-c", "web_search=\"disabled\"", "-c", "project_doc_max_bytes=0",
                    "-c", "mcp_servers={}", "--output-schema", schemaFile.path, "--color", "never"] +
                attachments + disabled.flatMap { ["--disable", $0] } + ["-"]
        case .claude:
            return ["--print", "--output-format", "json", "--json-schema", schema,
                    "--safe-mode", "--restricted", "--tools", "", "--strict-mcp-config",
                    "--disallowedTools", "mcp__*", "--permission-mode", "dontAsk",
                    "--permission-prompts", "none", "--disable-slash-commands", "--no-session-persistence"]
        }
    }

    /// Pump both pipes without blocking a cooperative executor, even when a CLI stalls or exits early.
    private func run(_ process: Process, input: Data) async throws -> (output: Data, succeeded: Bool) {
        let stdin = Pipe(), stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        let writer = stdin.fileHandleForWriting, reader = stdout.fileHandleForReading
        let writeFD = writer.fileDescriptor, readFD = reader.fileDescriptor
        guard fcntl(writeFD, F_SETNOSIGPIPE, 1) == 0, fcntl(writeFD, F_SETFL, O_NONBLOCK) == 0,
              fcntl(readFD, F_SETFL, O_NONBLOCK) == 0 else { throw POSIXError(.EIO) }
        try process.run()
        defer {
            if process.isRunning {
                let pid = process.processIdentifier
                kill(getpgid(pid) == pid ? -pid : pid, SIGKILL)
            }
        }

        let deadline = ContinuousClock.now + timeout
        var sent = 0, output = Data(), buffer = [UInt8](repeating: 0, count: 16384)
        while true {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw HarnessError.timeout }
            if sent < input.count {
                let count = input.withUnsafeBytes {
                    Darwin.write(writeFD, $0.baseAddress!.advanced(by: sent), input.count - sent)
                }
                if count > 0 {
                    sent += count
                    if sent == input.count { try writer.close() }
                } else if count < 0 && errno != EAGAIN && errno != EINTR {
                    throw POSIXError(.EIO)
                }
            }
            let count = Darwin.read(readFD, &buffer, buffer.count)
            if count > 0 {
                guard output.count + count <= 128 * 1024 else { throw HarnessError.invalid }
                output.append(contentsOf: buffer.prefix(count))
            } else if count < 0 && errno != EAGAIN && errno != EINTR {
                throw POSIXError(.EIO)
            } else if count == 0 && !process.isRunning {
                return (output, sent == input.count && process.terminationStatus == 0)
            } else {
                try await Task.sleep(for: .milliseconds(20))
            }
        }
    }
}

enum HarnessError: LocalizedError {
    case missing(Harness), failed(Harness), noEvidence, timeout, invalid, expiredSession

    // Never forward CLI diagnostics verbatim. They may include excerpts from the prompt.
    static func exitFailure(for harness: Harness, output: Data) -> HarnessError {
        if harness == .claude,
           let result = try? JSONSerialization.jsonObject(with: output) as? [String: Any],
           let message = result["result"] as? String,
           message.localizedCaseInsensitiveContains("OAuth session expired") {
            return .expiredSession
        }
        return .failed(harness)
    }

    var errorDescription: String? {
        switch self {
        case .missing(let harness):
            "Install \(harness == .codex ? "Codex CLI" : "Claude Code") or choose another harness."
        case .failed(let harness):
            "Check that \(harness.rawValue) is up to date and signed in. Run \(harness == .codex ? "codex login" : "claude auth login") in Terminal, then retry."
        case .expiredSession:
            "Your Claude Code session expired. Run claude auth login in Terminal, then retry or choose Codex."
        case .noEvidence:
            "There are no changed files to visualize."
        case .timeout:
            "The harness timed out. Retry or choose another harness."
        case .invalid:
            "The harness returned an invalid response. Retry or choose another harness."
        }
    }
}
