import Foundation
import Testing
@testable import PRCore

struct InboxHTTPTests {
    private func cli(_ script: String) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        return process
    }

    @Test func conditionalCLIReadAcceptsNotModifiedDespiteNonzeroExit() async throws {
        let request = InboxRequest("repos/org/app/pulls", etag: #""a""#)
        let command = cli(#"printf 'HTTP/2.0 304 Not Modified\r\nETag: W/"b"\r\nX-Poll-Interval: 45\r\n\r\n'; exit 1"#)
        let reply = try await request.run(command)
        #expect(command.arguments?.last == #"If-None-Match: "a""#)
        #expect(reply.status == 304 && reply.data.isEmpty)
        #expect(reply.etag == #"W/"b""# && reply.pollInterval == 45)
        await #expect(throws: GitHubFailure.self) {
            try await request.run(cli("printf 'HTTP/2.0 200 OK\\n\\n{}'; exit 1"))
        }
    }

    @Test func queryUsesStdinAndRetainsThrottleHeaders() async throws {
        let query = Data("private query".utf8)
        let command = cli(#"printf 'HTTP/2.0 429 Slow\nretry-after: 75\nX-RateLimit-Remaining: 0\nX-RateLimit-Reset: 1650000000\n\n'; cat; exit 1"#)
        let reply = try await InboxRequest(query: query).run(command)
        #expect(reply.status == 429 && reply.data == query && reply.retry == 75)
        #expect(reply.reset == Date(timeIntervalSince1970: 1_650_000_000))
        #expect(command.arguments?.contains("private query") == false)
    }

    @Test func authenticatedTokenPollsExposeOnlySelectedResponseHeaders() async throws {
        for poll in [InboxRequest("user", etag: #""a""#), InboxRequest(query: Data("{}".utf8))] {
            let reply = try await GitHubToken.inbox(poll, token: "github_pat_fixture") { request in
                let url = try #require(request.url)
                #expect(url.absoluteString == "https://api.github.com/\(poll.path)")
                #expect(request.httpMethod == (poll.query == nil ? "GET" : "POST"))
                #expect(request.httpBody == poll.query)
                #expect(request.value(forHTTPHeaderField: "If-None-Match") == poll.etag)
                #expect(request.value(forHTTPHeaderField: "Authorization") != nil)
                let headers = ["ETag": "\"abc\"", "Retry-After": "60"]
                let http = try #require(HTTPURLResponse(url: url, statusCode: 304, httpVersion: nil, headerFields: headers))
                return (Data(), http)
            }
            #expect(reply.status == 304 && reply.retry == 60 && reply.etag == #""abc""#)
        }
        let malformed = InboxResponse(status: 200) { _ in "\"a\"\r\nSecret: injected" }
        #expect(malformed.etag == nil)
    }
}
