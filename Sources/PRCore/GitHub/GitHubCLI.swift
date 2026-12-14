import Foundation

enum GitHubCLI {
    static func executable() throws -> URL {
        let search = ExecutableSearch.homebrew + [ExecutableSearch.localBin] + ExecutableSearch.path
        guard let executable = ExecutableSearch.find("gh", in: search) else {
            throw GitHubFailure("Install GitHub CLI and run gh auth login, or use a fine-grained token.")
        }
        return executable
    }

    static func command(_ path: String, put: [String: String]? = nil) throws -> Process {
        let env = ProcessInfo.processInfo.environment
        let process = Process()
        process.executableURL = try executable()
        var args = ["api", "--hostname", "github.com", "--method", put == nil ? "GET" : "PUT", path]
        if let put {
            for (key, value) in put { args += ["--raw-field", "\(key)=\(value)"] }
        }
        process.arguments = args
        var environment = env.filter { ["HOME", "USER", "GH_CONFIG_DIR", "XDG_CONFIG_HOME"].contains($0.key) }
        environment["GH_PROMPT_DISABLED"] = "1"
        environment["GH_NO_UPDATE_NOTIFIER"] = "1"
        environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        return process
    }

    static func request(_ path: String, put: [String: String]? = nil) async throws -> Data {
        let process = try command(path, put: put)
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
            if put != nil { throw GitHubFailure.writeFailed }
            throw GitHubFailure("GitHub CLI failed. Check gh auth status, your connection and repository access.")
        }
        return data
    }
}

extension GitHubClient {
    package static func isCLIAvailable() async -> Bool {
        (try? GitHubCLI.executable()) != nil
    }
}
