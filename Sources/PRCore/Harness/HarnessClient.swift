import Foundation

public struct HarnessClient: Sendable {
    private let executable: @Sendable (Harness) -> URL?
    private let timeout: Duration
    private let prefixArguments: [String]

    public init() {
        self.init(resolve: Self.find)
    }

    init(timeout: Duration = .seconds(180), prefixArguments: [String] = [], resolve: @escaping @Sendable (Harness) -> URL?) {
        self.prefixArguments = prefixArguments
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
                         harness: Harness, map: RepositoryMap? = nil, edit: DiagramEdit? = nil) async throws -> VisualResult {
        let prompt = try VisualizationPrompt(pull: pull, files: files, mode: mode, map: map, edit: edit)
        let output = try await request(harness, input: prompt.input, schema: prompt.schema)
        return try prompt.decode(output, for: harness)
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

    func request(_ harness: Harness, input: Data, schema: String, images: [ChatImage] = []) async throws -> Data {
        try Task.checkCancellation()
        guard let binary = executable(harness) else { throw HarnessError.missing(harness) }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let process = Process()
        process.executableURL = binary
        process.currentDirectoryURL = folder
        process.arguments = try prefixArguments + arguments(harness, in: folder, schema: schema, images: images)
        let env = ProcessInfo.processInfo.environment
        let keys = ["HOME", "TMPDIR", "LANG", "USER", "LOGNAME",
                    harness == .codex ? "CODEX_HOME" : "CLAUDE_CONFIG_DIR"]
        process.environment = env.filter { keys.contains($0.key) }
        process.environment?["PATH"] = binary.deletingLastPathComponent().path +
            ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

        do {
            let (output, status) = try await BoundedProcess.run(process, input: input, timeout: timeout, limit: 128 * 1024)
            try Task.checkCancellation()
            guard status == 0 else { throw HarnessError.exitFailure(for: harness, output: output) }
            return output
        } catch BoundedProcess.Failure.timeout {
            throw HarnessError.timeout
        } catch BoundedProcess.Failure.limit {
            throw HarnessError.invalid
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
