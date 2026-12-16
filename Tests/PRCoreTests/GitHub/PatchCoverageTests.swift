import Foundation
import Testing
@testable import PRCore

struct PatchCoverageTests {
    private let pull = PullRequest(repository: "org/app", number: 12, title: "", author: "dev", base: "main",
                                   head: "work", headSHA: "abc", updatedAt: .now, isDraft: false)
    private let diff = """
    @@ -1,2 +1,3 @@ class Feature {
     let id = 0
    -return 0
    +let x = value()
    +return x
    @@ -8,0 +10 @@
    +let flag = true
    \\ No newline at end of file
    """
    private let report = """
    {"version":1,"number":12,"run":99,"attempt":2,"repository":"org/app","head":"abc",
     "files":{"Sources/App.swift":{"1":0,"2":8,"10":0}}}
    """

    private func file(_ patch: String?) -> ChangedFile {
        .init(path: "Sources/App.swift", status: "modified", additions: 3, deletions: 1, patch: patch)
    }

    @Test func joinCountsOnlyInstrumentedAdditionsOnTheReviewedSide() throws {
        let addition = file(diff.replacingOccurrences(of: "\n", with: "\r\n"))
        #expect(addition.addedLines == [2, 3, 10])
        let binary = ChangedFile(path: "icon.png", status: "added", additions: 2, deletions: 0, patch: nil)
        let result = try PatchCoverage(report: Data(report.utf8), pull: pull, files: [addition, binary],
                                       run: 99, attempt: 2)
        #expect(result.executed == 1 && result.missed == 1 && result.unknown == 3)
        #expect(result.missedLines == ["Sources/App.swift": [10]])
    }

    @Test func incompletePatchesCannotRelocateEvidence() throws {
        for patch: String? in [nil, diff + "\n[patch truncated]", diff.replacingOccurrences(of: "+10", with: "+2"),
                               diff.replacingOccurrences(of: "+1,3", with: "+1,4")] {
            let result = try PatchCoverage(report: Data(report.utf8), pull: pull, files: [file(patch)],
                                           run: 99, attempt: 2)
            #expect(result.unknown == 3)
        }
    }

    @Test func wrappedCountersPreserveNeighboringHitsAndMisses() throws {
        let content = report.replacingOccurrences(of: #""2":8"#, with: #""2":8,"3":18446744073709551615"#)
        let result = try PatchCoverage(report: Data(content.utf8), pull: pull, files: [file(diff)], run: 99, attempt: 2)
        #expect(result.executed == 1 && result.missed == 1 && result.unknown == 1)
        #expect(result.missedLines == ["Sources/App.swift": [10]])
    }

    @Test func rejectOtherRevisionsAndInvalidHits() {
        for old in ["abc", "org/app", "12", "99", #""attempt":2"#, #""2":8"#] {
            let invalid = report.replacingOccurrences(of: old, with: old == #""2":8"# ? #""2":-1"# : "0")
            #expect(throws: GitHubFailure.self) {
                try PatchCoverage(report: Data(invalid.utf8), pull: pull, files: [file(diff)], run: 99, attempt: 2)
            }
        }
    }
}
