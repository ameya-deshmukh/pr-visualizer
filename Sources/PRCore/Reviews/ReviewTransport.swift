import Foundation

enum ReviewTransport {
    typealias Post = @Sendable (_ endpoint: String, _ payload: [String: String]) async throws -> Data

    static func post(using source: GitHubSource) -> Post {
        { endpoint, payload in
            let body = try JSONEncoder().encode(payload)
            try Task.checkCancellation()
            switch source {
            case .cli:
                let process = try GitHubCLI.command(endpoint)
                process.arguments = arguments(endpoint)
                return try await run(process, body: body)
            case .token:
                let request = try request(endpoint, body: body, token: GitHubToken.read())
                try Task.checkCancellation()
                let (data, response) = try await session.data(for: request)
                try check((response as? HTTPURLResponse)?.statusCode)
                return data
            }
        }
    }

    static func arguments(_ endpoint: String) -> [String] {
        ["api", "--hostname", "github.com", "--method", "POST", "--include", "--input", "-", endpoint]
    }

    static func run(_ process: Process, body: Data) async throws -> Data {
        let (data, exit) = try await BoundedProcess.run(process, input: body, timeout: .seconds(30), limit: 1024 * 1024)
        let header = String(decoding: data.prefix(64), as: UTF8.self).split(whereSeparator: \.isWhitespace)
        guard header.count >= 2, header[0].hasPrefix("HTTP/") else { throw UnconfirmedWrite() }
        try check(Int(header[1]))
        guard exit == 0, let boundary = data.range(of: Data("\r\n\r\n".utf8)) ?? data.range(of: Data("\n\n".utf8))
        else { throw UnconfirmedWrite() }
        return Data(data[boundary.upperBound...])
    }

    static func request(_ endpoint: String, body: Data, token: String) throws -> URLRequest {
        guard let url = URL(string: "https://api.github.com/\(endpoint)") else { throw GitHubFailure.changed }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("Bearer \(try GitHubToken.checked(token))", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("PR-Visualizer", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return request
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 30
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }()

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }

    private static func check(_ status: Int?) throws {
        switch status {
        case 200, 201: return
        case 401: throw GitHubFailure("GitHub rejected your credentials. Reconnect your account.")
        case 403, 404: throw GitHubFailure("Check Pull requests write permission, repository access and rate limits.")
        case 409: throw GitHubFailure.changed
        case 422: throw GitHubFailure("GitHub declined the review. Check the revision and any pending review on GitHub.")
        case 429: throw GitHubFailure("GitHub’s rate limit was reached. Wait before refreshing.")
        default: throw UnconfirmedWrite()
        }
    }
}
