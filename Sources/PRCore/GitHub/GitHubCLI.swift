import Foundation

enum GitHubCLI {
    /// Finder launches with a minimal PATH. Use installed gh directly and leave credentials in gh.
    static func command(_ path: String) throws -> Process {
        let env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let search = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin"]
            + (env["PATH"] ?? "").components(separatedBy: ":").filter { $0.hasPrefix("/") }
        guard let executable = search.map({ "\($0)/gh" }).first(where: FileManager.default.isExecutableFile) else {
            throw GitHubFailure("Install GitHub CLI and run gh auth login, or use a fine-grained token.")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["api", "--hostname", "github.com", "--method", "GET", path]
        var environment = env.filter { ["HOME", "USER", "GH_CONFIG_DIR", "XDG_CONFIG_HOME"].contains($0.key) }
        environment["GH_PROMPT_DISABLED"] = "1"
        environment["GH_NO_UPDATE_NOTIFIER"] = "1"
        environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    static func get(_ path: String) async throws -> Data {
        let process = try command(path)
        let output = Pipe()
        process.standardOutput = output
        try Task.checkCancellation()
        do { try process.run() }
        catch { throw GitHubFailure("Unable to start GitHub CLI.") }

        let timer = Task {
            try await Task.sleep(for: .seconds(45))
            if process.isRunning { process.terminate() }
        }
        defer { timer.cancel() }
        let data = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    let data = output.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    continuation.resume(returning: data)
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        try Task.checkCancellation()
        guard process.terminationStatus == 0 else {
            throw GitHubFailure("GitHub CLI failed. Check gh auth status, your connection and repository access.")
        }
        return data
    }
}
