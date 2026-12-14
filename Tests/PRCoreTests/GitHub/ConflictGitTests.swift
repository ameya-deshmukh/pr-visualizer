import Foundation
import Testing
@testable import PRCore

struct ConflictGitTests {
    func commit(_ repo: BareRepository, value: String, extra: String, parent: String? = nil) async throws -> String {
        let blob = try await repo.object(["hash-object", "-w", "--stdin"], input: Data("top\n\(value)\nend\n".utf8))
        let clean = try await repo.object(["hash-object", "-w", "--stdin"], input: Data(extra.utf8))
        let tree = try await repo.object(["mktree"], input: Data("""
        100644 blob \(clean)\tclean
        100755 blob \(blob)\tfile name.swift

        """.utf8))
        var args = ["commit-tree", tree, "-m", "Fixture"]
        if let parent { args += ["-p", parent] }
        return try await repo.object(args)
    }

    @Test(arguments: [false, true])
    func twoParentMergePreservesCleanChangesAndRejectsBranchRaces(race: Bool) async throws {
        let remote = try BareRepository()
        try await remote.git(["init", "--bare", "--template="])
        try await remote.git(["config", "user.name", "example"])
        try await remote.git(["config", "user.email", "example@example.invalid"])
        try await remote.git(["config", "uploadpack.allowfilter", "true"])
        let root = try await commit(remote, value: "zero", extra: "original")
        let head = try await commit(remote, value: "one", extra: "original", parent: root)
        let base = try await commit(remote, value: "two", extra: "changed", parent: root)
        try await remote.git(["update-ref", "refs/heads/main", base])
        try await remote.git(["update-ref", "refs/heads/feature/pr", head])
        let pull = PullRequest(repository: "org/repo", number: 9, title: "Fixture", author: "dev", base: "main",
                               head: "feature/pr", headSHA: head, updatedAt: .now, isDraft: false)
        let target = MergeTarget(pull: pull, baseSHA: base, sameRepository: true, state: .conflicts)
        let local = try BareRepository()
        let files = try await local.prepare(target: target, remote: remote.directory.absoluteString)
        #expect(files.map(\.path) == ["file name.swift"])
        #expect(files.first?.mode == "100755")
        let prompt = try ConflictPrompt(files: files, title: "Fixture")
        let edits = try prompt.decode(Data("""
        {"resolutions":[{"id":0,"resolved":true,"lines":["both"],"reason":"Keep the intent."}]}
        """.utf8))
        #expect(edits[0].ours == ["one"] && edits[0].theirs == ["two"])
        let result = try await local.commit(files: files, edits: edits, target: target, account: "dev")
        #expect(try await local.object(["rev-parse", result + "^1"]) == head)
        #expect(try await local.object(["rev-parse", result + "^2"]) == base)
        #expect(try await remote.object(["rev-parse", "feature/pr"]) == head)
        if race {
            // A plain fast-forward check would allow a push after this rewind.
            try await remote.git(["update-ref", "refs/heads/feature/pr", root])
            await #expect(throws: ConflictError.self) { try await local.push(result, for: target) }
            #expect(try await remote.object(["rev-parse", "feature/pr"]) == root)
        } else {
            try await local.push(result, for: target)
            #expect(try await remote.object(["rev-parse", "feature/pr"]) == result)
            #expect(try await remote.git(["cat-file", "blob", "feature/pr:file name.swift"]) == Data("top\nboth\nend\n".utf8))
            #expect(try await remote.git(["cat-file", "blob", "feature/pr:clean"]) == Data("changed".utf8))
        }
        #expect(try await remote.object(["rev-parse", "main"]) == base)
    }

    @Test func structuralAndNonFileConflictsFailClosed() throws {
        let sha = String(repeating: "a", count: 40)
        let stages = "\(sha)\0" + "100644 \(sha) 2\tfile\0" + "100644 \(sha) 3\tfile\0\0"
        let conflict = "1\0file\0CONFLICT (contents)\0message\0"
        let tree = try MergeTree(Data((stages + conflict).utf8))
        #expect(tree.paths == ["file": "100644"])
        for data in [stages, stages + conflict + "1\0other\0CONFLICT (rename/delete)\0message\0",
                     stages.replacingOccurrences(of: "100644", with: "120000") + conflict,
                     stages + "1\0file\0CONFLICT (binary)\0message\0"] {
            #expect(throws: ConflictError.self) { try MergeTree(Data(data.utf8)) }
        }
    }
}
