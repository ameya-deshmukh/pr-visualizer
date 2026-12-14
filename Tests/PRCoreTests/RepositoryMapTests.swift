import Foundation
import Testing
@testable import PRCore

@Test func repositoryMapHasStablePositionsAcrossInputOrder() throws {
    let paths = ["src/run.py", "src/loop.py", "src/model_router.py", "src/provider_pool.py",
                 "src/browser_backend.py", "src/browser_session.py", "src/worker.py", "src/storage.py",
                 "src/state.py", "src/page.py", "tests/watchdog.py", "src/.env", "vendor/agent.py"]
    let map = RepositoryMap.build(paths: paths, origin: .repository)
    #expect(map.isValid)
    #expect(map == RepositoryMap.build(paths: paths.reversed() + paths, origin: .repository))
    #expect(map.planes.map(\.name) == ["Control plane", "Probabilistic plane", "Execution plane", "State & data"])
    #expect(map.planes[2].components.map(\.name) == ["Worker", "Browser session", "Browser backend"])
    #expect(try JSONDecoder().decode(RepositoryMap.self, from: JSONEncoder().encode(map)) == map)
    #expect(!map.components.contains { $0.name == "Watchdog" })
}

@Test func mapHandlesCustomModulesAndTinyRepositories() {
    let custom = RepositoryMap.build(paths: ["Sources/Fruit/PearPicker.swift", "Sources/Fruit/Apple.swift"],
                                     origin: .changes)
    #expect(custom.planes.first?.name == "Fruit")
    #expect(custom.components.map(\.name) == ["Apple", "Pear Picker"])
    for paths in [[], ["README.md"], ["abc/main.go"], ["main.swift", "src/Main.swift"]] {
        #expect(RepositoryMap.build(paths: paths, origin: .changes).isValid)
    }
}

@Test func mapReadsOnlyTheSelectedRepositoryTree() async throws {
    let client = GitHubClient { path in
        #expect(path == "repos/example/app/git/trees/HEAD?recursive=1")
        return Data(#"{"truncated":true,"tree":[{"path":"src/main.go","type":"blob"},{"path":"vendor.py","type":"tree"}]}"#.utf8)
    }
    await #expect(throws: GitHubFailure.self) { try await client.repositoryMap(for: "../repo") }
    let map = try await client.repositoryMap(for: "example/app")
    #expect(map.origin == .partialTree)
    #expect(map.components.map(\.name) == ["Main"])
}
