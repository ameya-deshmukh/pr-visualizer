import Foundation

struct InboxRequest: Sendable {
    let path: String
    let etag: String?
    let query: Data?

    init(_ path: String, etag: String? = nil) {
        self.path = path
        self.etag = etag
        query = nil
    }

    init(query: Data) {
        path = "graphql"
        etag = nil
        self.query = query
    }

    func send(using source: GitHubSource) async throws -> InboxResponse {
        switch source {
        case .token: try await GitHubToken.inbox(self, token: GitHubToken.read())
        case .cli: try await run(GitHubCLI.command(path, graphql: query != nil))
        }
    }

    func run(_ process: Process) async throws -> InboxResponse {
        process.arguments?.append("--include")
        if let etag { process.arguments? += ["--header", "If-None-Match: \(etag)"] }
        if query != nil { process.arguments? += ["--input", "-"] }
        let (data, code) = try await BoundedProcess.run(process, input: query ?? Data(),
                                                        timeout: .seconds(45), limit: 64 * 1024 * 1024)
        guard let split = data.range(of: Data("\r\n\r\n".utf8)) ?? data.range(of: Data("\n\n".utf8)) else {
            throw InboxResponse.invalid
        }
        let lines = String(decoding: data[..<split.lowerBound], as: UTF8.self).split(whereSeparator: \.isNewline)
        // gh exits nonzero on 304 and HTTP errors. Preserve these responses for caching and rate limits.
        guard let first = lines.first, first.hasPrefix("HTTP/"),
              let raw = first.split(separator: " ").dropFirst().first, let status = Int(raw),
              code == 0 || status == 304 || status >= 400 || (query != nil && status == 200)
        else { throw InboxResponse.invalid }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let pair = line.split(separator: ":", maxSplits: 1)
            if pair.count == 2 { headers[pair[0].lowercased()] = pair[1].trimmingCharacters(in: .whitespaces) }
        }
        return InboxResponse(status: status, data: Data(data[split.upperBound...])) { headers[$0] }
    }
}

struct InboxResponse: Sendable {
    static let invalid = GitHubFailure("Couldn’t read GitHub’s response. Check your connection and GitHub sign-in.")
    let status: Int
    let data: Data
    let etag: String?
    let retry: TimeInterval?
    let reset: Date?
    let pollInterval: TimeInterval?

    init(status: Int, data: Data = Data(), header: (String) -> String? = { _ in nil }) {
        self.status = status
        self.data = data
        let tag = header("etag")
        etag = tag?.wholeMatch(of: /(?:W\/)?"[!#-~]{1,512}"/) != nil ? tag : nil
        retry = header("retry-after").flatMap(UInt32.init).map(TimeInterval.init)
        pollInterval = header("x-poll-interval").flatMap(UInt32.init).map(TimeInterval.init)
        if header("x-ratelimit-remaining") == "0", let value = header("x-ratelimit-reset").flatMap(UInt64.init) {
            reset = Date(timeIntervalSince1970: TimeInterval(value))
        } else { reset = nil }
    }
}
