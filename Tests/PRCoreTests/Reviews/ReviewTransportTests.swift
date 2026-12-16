import Foundation
import Testing
@testable import PRCore

struct ReviewTransportTests {
    private let endpoint = "repos/team/app/pulls/4/reviews"

    private func cli(_ script: String) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        return process
    }

    @Test func bothTransportsSendTheSameJSONWithoutPuttingNotesInArguments() async throws {
        let draft = ReviewFixture().draft(.comment, note: "Review\nline & --flag")
        let json = try JSONEncoder().encode(draft.payload)
        let request = try ReviewTransport.request(endpoint, body: json, token: "github_pat_example")
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://api.github.com/\(endpoint)")
        #expect(request.httpBody == json)
        #expect(ReviewTransport.arguments(endpoint) ==
                ["api", "--hostname", "github.com", "--method", "POST", "--include", "--input", "-", endpoint])
        for ending in ["\\n", "\\r\\n"] {
            let process = cli("printf 'HTTP/2.0 200 OK\(ending)Date: now\(ending)\(ending)'; cat")
            #expect(try await ReviewTransport.run(process, body: json) == json)
        }
    }

    @Test func rejectionsAndIndeterminateResultsAreDistinct() async {
        let input = Data("{}".utf8)
        for code in [401, 403, 404, 409, 422, 429] {
            let process = cli("cat >/dev/null; printf 'HTTP/2.0 \(code) Error\\n\\nprivate'; exit 1")
            let failure = await #expect(throws: GitHubFailure.self) { try await ReviewTransport.run(process, body: input) }
            #expect(failure?.localizedDescription.contains("private") == false)
        }
        for reply in ["", "HTTP/2.0 200 OK", "HTTP/2.0 500 Error\\n\\nprivate"] {
            let process = cli("cat >/dev/null; printf '\(reply)'")
            await #expect(throws: UnconfirmedWrite.self) { try await ReviewTransport.run(process, body: input) }
        }
    }
}
