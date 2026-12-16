import Foundation
import Testing
@testable import PRCore

struct GitHubTransportTests {
    private func process(_ script: String) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]
        return process
    }

    @Test func stalledCLIThatIgnoresTerminationDoesNotHoldThePipeOpen() async throws {
        let cli = process("trap '' TERM; exec /bin/sleep 10")
        let start = ContinuousClock.now
        await #expect(throws: UnconfirmedWrite.self) {
            try await GitHubCLI.run(cli, writing: true, timeout: .milliseconds(150))
        }
        #expect(start.duration(to: .now) < .seconds(5))
        for _ in 0..<100 where cli.isRunning { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!cli.isRunning)
    }

    @Test func cancelledReadStopsTheChild() async throws {
        let cli = process("exec /bin/sleep 10")
        let task = Task { try await GitHubCLI.run(cli, writing: false) }
        for _ in 0..<100 where !cli.isRunning { try await Task.sleep(for: .milliseconds(10)) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        for _ in 0..<100 where cli.isRunning { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!cli.isRunning)
    }

    @Test func cliSeparatesHeadersFromBodyAndTreatsIncompleteOutputAsUnconfirmed() async throws {
        for newline in ["\\n", "\\r\\n"] {
            let cli = process("printf 'HTTP/2.0 202 Accepted\(newline)Date: today\(newline)\(newline){}'")
            #expect(try await GitHubCLI.run(cli, writing: true) == Data("{}".utf8))
        }
        for script in ["exit 1", "printf 'HTTP/2.0 200 OK'", "printf 'HTTP/2.0 503 Error\\n\\n{}'; exit 1"] {
            await #expect(throws: UnconfirmedWrite.self) { try await GitHubCLI.run(process(script), writing: true) }
        }
    }

    @Test func explicitRejectionsReturnSpecificGuidanceWithoutResponseContents() async throws {
        for (status, hint) in [(401, "credentials"), (403, "permissions"), (405, "blocked"),
                               (409, "changed"), (422, "changed"), (429, "rate limit")] {
            let cli = process("printf 'HTTP/2.0 \(status) Error\\n\\nprivate'; exit 1")
            let failure = await #expect(throws: GitHubFailure.self) { try await GitHubCLI.run(cli, writing: true) }
            #expect(failure?.localizedDescription.contains(hint) == true)
            #expect(failure?.localizedDescription.contains("private") == false)
        }
    }
}
