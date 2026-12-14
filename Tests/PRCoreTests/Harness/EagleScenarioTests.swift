import Foundation
import Testing
@testable import PRCore

struct EagleScenarioTests {
    private let map = RepositoryMap(planes: [.init("Jobs", [.init("Queue", .input), .init("Browser", .browser)])],
                                    origin: .sample)
    private let pull = PullRequest(repository: "test/jobs", number: 2, title: "Reject late tasks",
                                   author: "test", base: "main", head: "fix", headSHA: "abc",
                                   updatedAt: .now, isDraft: false)
    private let files = [ChangedFile(path: "Queue.swift", status: "modified", additions: 1, deletions: 0,
                                     patch: "+ guard !closed else { return }")]
    private var story: EagleScenario {
        let start = EagleScenario.Step(0, "Add task", "queued", "The queue gets a late task.",
                                       [.init(0, "enqueue", "task B", .send)])
        return EagleScenario(title: "Can the browser come back?", setup: "Job B arrives after shutdown.",
                             edgeCase: "The worker has shut down.", change: "A closed queue refuses new work.",
                             before: [start, .init(0, "Accept", "accepted", "A worker claims it.", [.init(1, "take", "B", .call)]),
                                      .init(1, "Launch", "open", "The browser relaunches.", [.init(1, "launch", "open", .reply)])],
                             after: [start, .init(0, "Check", "closed", "The queue has stopped.", [.init(0, "closed", "true", .check)]),
                                     .init(0, "Reject", "rejected", "There is no launch.", [.init(0, "reject", "B", .stop)])],
                             files: ["Queue.swift"], parts: [.init("Queue", "Owns admission.", "Queue.swift", "closed"),
                                                            .init("Worker", "Starts a browser.", "Queue.swift")])
    }

    @Test(arguments: Harness.allCases)
    func bothHarnessesReceiveFixedAssets(_ harness: Harness) async throws {
        let data = String(decoding: try JSONEncoder().encode(story), as: UTF8.self)
        let result = try await withFakeCLI("""
        input=$(cat)
        case "$input" in *"Browser"*"Queue.swift"* ) ;; *) exit 2 ;; esac
        case "$1" in
            --no-daemon) printf '%s' '\(data)' ;;
            --print) printf '%s' '{"is_error":false,"structured_output":\(data)}' ;;
            *) exit 1 ;;
        esac
        """) { try await $0.generate(pull: pull, files: files, mode: .eagle, harness: harness, map: map) }
        #expect(result == .eagle(map, story))
    }

    @Test func rejectsInventedComponentsAndUngroundedStories() throws {
        let prompt = try EaglePrompt(map: map, pull: pull, files: files)
        _ = try JSONSerialization.jsonObject(with: Data(prompt.schema.utf8))
        let encoded = String(decoding: try JSONEncoder().encode(story), as: UTF8.self)
        for (key, value) in [("\"node\":1", "\"node\":2"), ("Queue.swift", "Imaginary.swift"),
                             ("\"part\":1", "\"part\":-1"), ("\"part\":0", "\"part\":2"),
                             ("\"kind\":\"check\"", "\"kind\":\"other\""),
                             ("\"file\":\"Queue.swift\"", "\"file\":\"Bogus.swift\""),
                             ("\"action\":", "\"extra\":0,\"action\":"), ("Reject", " ")] {
            let invalid = encoded.replacingOccurrences(of: key, with: value)
            #expect(throws: HarnessError.self) { try prompt.decode(Data(invalid.utf8)) }
        }
        var object = try #require(JSONSerialization.jsonObject(with: Data(encoded.utf8)) as? [String: Any])
        object["after"] = object["before"]
        #expect(throws: HarnessError.self) { try prompt.decode(JSONSerialization.data(withJSONObject: object)) }
        let invalid = RepositoryMap(planes: [], origin: .repository)
        #expect(throws: HarnessError.self) { try EaglePrompt(map: invalid, pull: pull, files: files) }
    }

    @Test func sourcePreviewUsesOnlyAnActualLineOfTheCitedPatch() {
        #expect(story.parts[0].excerpt(in: files)?.match == "+ guard !closed else { return }")
        #expect(story.parts[1].excerpt(in: files)?.match == nil)
        #expect(EagleScenario.Part("A", "B", "Queue.swift", "fake").excerpt(in: files)?.match == nil)
    }

    @Test func sourceContextStopsAtHunkBoundariesAndIgnoresPartialIdentifiers() throws {
        let change = ChangedFile(path: "Queue.swift", status: "modified", additions: 2, deletions: 0, patch: """
        @@ -1 +1,2 @@
        + let disclosed = true
        @@ -20 +21,3 @@
          func end() {
        +   closed = true
          }
        @@ -50 +53,2 @@
        + another()
        """)
        let excerpt = try #require(story.parts[0].excerpt(in: [change]))
        #expect(excerpt.match == "+   closed = true")
        #expect(excerpt.lines.first == "@@ -20 +21,3 @@")
        #expect(excerpt.lines.last == "  }")
    }
}
