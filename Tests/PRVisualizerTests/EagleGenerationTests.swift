import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

private actor ExampleTree {
    private(set) var requests = 0
    let available: Bool

    init(available: Bool) { self.available = available }

    func get(_ path: String) throws -> Data {
        if path.contains("git/trees") {
            requests += 1
            guard available else { throw GitHubFailure("Missing permission") }
            let name = requests == 1 ? "worker" : "run"
            return Data("""
            {"truncated":false,"tree":[{"type":"blob","path":"\(name).swift"}]}
            """.utf8)
        }
        if path.contains("/files?") {
            return Data(#"[{"filename":"pool.swift","status":"modified","additions":1,"deletions":0,"patch":"+ reject()"}]"#.utf8)
        }
        return Data(#"{"head":{"ref":"feat/draft-sync","sha":"f5dc842"}}"#.utf8)
    }
}

@MainActor @Test(arguments: [true, false])
func eagleGeneratesOnDemandAndReusesItsComponents(treeAccess: Bool) async throws {
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set("alice", forKey: "login")
    defaults.set(GitHubSource.token.rawValue, forKey: "connection")
    let binary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: binary) }
    let first = EagleScenario.Step(0, "Receive", "late", "A late task arrives.", [.init(0, "add", "A", .send)])
    let second = EagleScenario.Step(0, "Check", "closed", "The session is closed.", [.init(1, "closed", "true", .check)])
    let story = EagleScenario(title: "A late task", setup: "Job A comes in.", edgeCase: "The session ended.",
                              change: "The worker checks the closed flag.",
                              before: [first, second, .init(0, "Open", "open", "The session returns.", [.init(1, "open", "ok", .reply)])],
                              after: [first, second, .init(0, "Reject", "stopped", "The session stays closed.", [.init(1, "reject", "no", .stop)])],
                              files: ["pool.swift"], parts: [.init("Pool", "Queues jobs.", "pool.swift"),
                                                             .init("Session", "Owns a browser.", "pool.swift", "reject")])
    let data = String(decoding: try JSONEncoder().encode(story), as: UTF8.self)
    let expected = treeAccess ? "Worker" : "Pool"
    try Data("""
    #!/bin/sh
    case "$(cat)" in *'"component":"\(expected)"'*) printf '%s' '\(data)' ;; *) exit 1 ;; esac
    """.utf8).write(to: binary)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
    let tree = ExampleTree(available: treeAccess)
    let state = Workspace(defaults: defaults, runner: HarnessClient(timeout: .seconds(15)) { _ in binary }) { _ in
        GitHubClient { try await tree.get($0) }
    }
    state.select(Demo.pulls[0])
    state.mode = .eagle
    while state.loadingFiles { try await Task.sleep(for: .milliseconds(10)) }
    #expect(state.filesError == nil)
    try #require(state.files.first?.path == "pool.swift")
    #expect(await tree.requests == 0)
    for _ in 0..<2 {
        state.generate()
        while state.generating { try await Task.sleep(for: .milliseconds(10)) }
        let map = try #require(state.repositoryMap)
        #expect(state.generationError == nil)
        #expect(map.origin == (treeAccess ? .repository : .changes))
        #expect(state.generated == .eagle(map, story))
    }
    #expect(await tree.requests == 1)
    let cache = RepositoryMaps(defaults: defaults)
    #expect((cache.read("paperplane/editor", account: "alice") != nil) == treeAccess)
    state.rebuildMap()
    while state.generating { try await Task.sleep(for: .milliseconds(10)) }
    #expect(await tree.requests == 2)
    #expect((state.generated == nil) == treeAccess)
    #expect((state.generationError == nil) == treeAccess)
}
