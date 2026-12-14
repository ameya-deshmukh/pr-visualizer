import Foundation

/// Git never materializes a working tree or inherits user hooks, remote rewrites or external merge drivers.
final class BareRepository: Sendable {
    let directory: URL
    private let source: GitHubSource?

    // Without a GitHub connection Git can only communicate with local fixture repositories.
    init(source: GitHubSource? = nil) throws {
        self.source = source
        directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
    }

    deinit {
        let url = directory
        DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: url) }
    }

    private func environment() throws -> [String: String] {
        var env = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C",
                   "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
                   "GIT_ATTR_NOSYSTEM": "1", "GIT_ALLOW_PROTOCOL": source == nil ? "file" : "https"]
        switch source {
        case .cli:
            for key in ["HOME", "USER", "GH_CONFIG_DIR", "XDG_CONFIG_HOME"] {
                env[key] = ProcessInfo.processInfo.environment[key]
            }
            env["GH_PROMPT_DISABLED"] = "1"
            env["GH_NO_UPDATE_NOTIFIER"] = "1"
            env["PATH"] = try GitHubCLI.executable().deletingLastPathComponent().path + ":/usr/bin:/bin"
            env["GIT_CONFIG_COUNT"] = "1"
            env["GIT_CONFIG_KEY_0"] = "credential.helper"
            env["GIT_CONFIG_VALUE_0"] = "!gh auth git-credential"
        case .token:
            // Scope the header to github.com and this Git child. Never write it to config or argv.
            let token = try GitHubToken.checked(GitHubToken.read())
            let basic = Data("x-access-token:\(token)".utf8).base64EncodedString()
            env["GIT_CONFIG_COUNT"] = "1"
            env["GIT_CONFIG_KEY_0"] = "http.https://github.com/.extraHeader"
            env["GIT_CONFIG_VALUE_0"] = "Authorization: Basic \(basic)"
        case nil: break
        }
        return env
    }

    @discardableResult
    func git(_ args: [String], input: Data = Data(), status: Int32 = 0) async throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.currentDirectoryURL = directory
        process.environment = try environment()
        process.arguments = ["-c", "core.hooksPath=/dev/null", "-c", "http.followRedirects=false",
                             "-c", "core.attributesFile=/dev/null", "-c", "gc.auto=0"] + args
        do {
            let (output, code) = try await BoundedProcess.run(process, input: input, timeout: .seconds(100),
                                                              limit: 1024 * 1024)
            guard code == status else { throw ConflictError.git }
            return output
        } catch BoundedProcess.Failure.limit {
            throw ConflictError.tooLarge
        } catch {
            try Task.checkCancellation()
            throw args.first == "push" ? ConflictError.push : ConflictError.git
        }
    }

    func object(_ args: [String], input: Data = Data()) async throws -> String {
        let data = try await git(args, input: input)
        let sha = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
        guard sha.wholeMatch(of: /[0-9a-f]{40}/) != nil else { throw ConflictError.git }
        return sha
    }

    func prepare(target: MergeTarget, remote: String) async throws -> [ConflictFile] {
        let head = target.pull.headSHA, base = target.baseSHA
        try await git(["init", "--bare", "--template=", "--quiet"])
        try await git(["check-ref-format", "refs/heads/\(target.pull.head)"])
        try await git(["config", "remote.origin.url", remote])
        try await git(["fetch", "--quiet", "--no-tags", "--no-recurse-submodules", "--no-auto-maintenance",
                       "--filter=blob:none", "origin", "\(head):refs/heads/pr", "\(base):refs/heads/base"])
        let output = try await git(["merge-tree", "--write-tree", "--messages", "-z", head, base], status: 1)
        let merge = try MergeTree(output)
        try await git(["read-tree", merge.tree])
        var files: [ConflictFile] = []
        var bytes = 0
        for (path, mode) in merge.paths.sorted(by: { $0.key < $1.key }) {
            let blob = try await git(["cat-file", "blob", "\(merge.tree):\(path)"])
            bytes += blob.count
            guard bytes <= 4 * 1024 * 1024 else { throw ConflictError.tooLarge }
            files.append(try ConflictFile(path: path, mode: mode, blob: blob, head: head, base: base))
        }
        return files
    }

    func commit(files: [ConflictFile], edits: [ConflictEdit], target: MergeTarget, account: String) async throws -> String {
        var index = Data()
        for file in files {
            let blob = try await object(["hash-object", "-w", "--stdin"], input: file.resolved(with: edits))
            index += Data("\(file.mode) \(blob)\t\(file.path)\0".utf8)
        }
        try await git(["update-index", "-z", "--index-info"], input: index)
        let tree = try await object(["write-tree"])
        return try await object(["-c", "user.name=\(account)", "-c", "user.email=\(account)@users.noreply.github.com",
                                 "commit-tree", tree, "-p", target.pull.headSHA, "-p", target.baseSHA,
                                 "-m", "Resolve merge conflicts for PR #\(target.pull.number)"])
    }

    func push(_ commit: String, for target: MergeTarget) async throws {
        // Only publish a direct descendant. The exact lease also rejects a rewind or branch deletion.
        let ref = "refs/heads/\(target.pull.head)"
        let parent = try await object(["rev-parse", "\(commit)^1"])
        guard parent == target.pull.headSHA else { throw ConflictError.push }
        try await git(["push", "--porcelain", "--force-with-lease=\(ref):\(parent)",
                       "origin", "\(commit):\(ref)"])
    }
}
