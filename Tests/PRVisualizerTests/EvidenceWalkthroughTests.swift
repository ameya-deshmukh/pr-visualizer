@testable import PRCore
import SwiftUI
import Testing
@testable import PRVisualizer

@MainActor
struct EvidenceWalkthroughTests {
    private func file(_ path: String, patch: String? = nil) -> ChangedFile {
        .init(path: path, status: "modified", additions: 3, deletions: 1, patch: patch)
    }

    @Test func fileRolePutsTestsBeforeUIHeuristics() {
        #expect(EvidenceSection.section(for: file("Tests/ScreenView.swift")) == .tests)
        #expect(EvidenceSection.section(for: file("src/profile.test.tsx")) == .tests)
        #expect(EvidenceSection.section(for: file("Sources/Panel.swift", patch: "+struct Panel: View {")) == .behavior)
        #expect(EvidenceSection.section(for: file("README.md")) == .behavior)
        #expect(EvidenceSection.section(for: file("Sources/Storage.swift")) == .implementation)
    }

    @Test func eachAnchorOpensTheFirstAddedLineOfItsOwnHunk() {
        let patch = """
        @@ -1,2 +1,3 @@ func submit() {
         let value = 3
        -save(value)
        +try save(value)
        +return
        @@ -7,0 +9 @@
        +announce()
        """
        let source = file("Sources/Model.swift", patch: patch)
        let rows = EvidenceHunk.hunks(in: source)
        #expect(rows == [.init(line: 2, title: "func submit() {"), .init(line: 9, title: "announce()")])
        #expect(rows.compactMap { PatchReference(path: source.path, line: $0.line ?? 0).offset(in: source) } == [3, 6])
        for partial in [file("Icon.png"), file("Model.swift", patch: patch + "\n[patch truncated]")] {
            #expect(EvidenceHunk.hunks(in: partial).compactMap(\.line).isEmpty)
        }
    }

    @Test func narrowPaneFitsCoverageAndLongLabelsInBothAppearances() throws {
        let pull = PullRequest(repository: "org/pilot", number: 2, title: "", author: "dev", base: "main",
                               head: "refs", headSHA: "abc", updatedAt: .now, isDraft: false)
        let path = "Sources/" + String(repeating: "Long", count: 60) + ".swift"
        let files = [file(path, patch: "@@ -1 +1,3 @@\n-before\n+first\n+second\n+third")]
        let report = """
        {"version":1,"number":2,"repository":"org/pilot","head":"abc","run":4,"attempt":1,
         "files":{"\(path)":{"1":1,"2":0,"3":0}}}
        """
        let measured = try PatchCoverage(report: Data(report.utf8), pull: pull, files: files, run: 4, attempt: 1)
        for scheme in [ColorScheme.dark, .light] {
            for coverage in [nil, measured] {
                let view = EvidenceWalkthrough(files: files, coverage: coverage, loading: false) { _, _ in }
                    .environment(\.colorScheme, scheme).frame(width: 410)
                var size = CGSize.zero
                ImageRenderer(content: view).render { result, _ in size = result }
                #expect(size.width == 410 && size.height > 0 && size.height < 145)
            }
        }
    }
}
