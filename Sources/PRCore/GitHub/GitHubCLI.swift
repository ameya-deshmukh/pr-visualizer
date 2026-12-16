import Foundation

enum GitHubCLI {
    static func executable() throws -> URL {
        let search = ExecutableSearch.homebrew + [ExecutableSearch.localBin] + ExecutableSearch.path
        guard let executable = ExecutableSearch.find("gh", in: search) else {
            throw GitHubFailure("Install GitHub CLI and run gh auth login, or use a fine-grained token.")
        }
        return executable
    }

    static func command(_ path: String, put: [String: String]? = nil, graphql: Bool = false) throws -> Process {
        let env = ProcessInfo.processInfo.environment
        let process = Process()
        process.executableURL = try executable()
        let method = graphql ? "POST" : (put == nil ? "GET" : "PUT")
        var args = ["api", "--hostname", "github.com", "--method", method, path]
        if let put {
            args.append("--include")
            for (key, value) in put { args += ["--raw-field", "\(key)=\(value)"] }
        }
        process.arguments = args
        var environment = env.filter { ["HOME", "USER", "GH_CONFIG_DIR", "XDG_CONFIG_HOME"].contains($0.key) }
        environment["GH_PROMPT_DISABLED"] = "1"
        environment["GH_NO_UPDATE_NOTIFIER"] = "1"
        environment["PATH"] = "/usr/bin:/bin:/usr/sbin:/sbin"
        process.environment = environment
        return process
    }

    static func request(_ path: String, put: [String: String]? = nil) async throws -> Data {
        try await run(command(path, put: put), writing: put != nil)
    }

    static func run(_ process: Process, writing: Bool, timeout: Duration = .seconds(45)) async throws -> Data {
        let data: Data, status: Int32
        do {
            (data, status) = try await BoundedProcess.run(process, input: Data(), timeout: timeout,
                                                         limit: writing ? 1024 * 1024 : 64 * 1024 * 1024)
        } catch {
            try Task.checkCancellation()
            if writing { throw UnconfirmedWrite() }
            switch error {
            case BoundedProcess.Failure.timeout: throw GitHubFailure("GitHub CLI timed out. Check your connection and refresh.")
            case BoundedProcess.Failure.limit: throw GitHubFailure("The GitHub response was too large to load.")
            default: throw GitHubFailure("Couldn’t run GitHub CLI. Check your installation.")
            }
        }
        if writing {
            // gh exits nonzero for both HTTP rejections and lost connections. Only trust the HTTP status.
            let header = String(decoding: data.prefix(64), as: UTF8.self).split(separator: " ")
            guard header.count >= 2, header[0].hasPrefix("HTTP/") else { throw UnconfirmedWrite() }
            try GitHubClient.checkWriteStatus(Int(header[1]))
            guard status == 0, let boundary = data.range(of: Data("\r\n\r\n".utf8)) ?? data.range(of: Data("\n\n".utf8))
            else { throw UnconfirmedWrite() }
            return Data(data[boundary.upperBound...])
        }
        guard status == 0 else {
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
