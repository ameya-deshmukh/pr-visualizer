import Testing
@testable import PRCore
@testable import PRVisualizer

struct PatchExcerptTests {
    @Test func citationAndGutterShareTheSameVerifiedCoordinates() {
        let patch = "@@ -10,2 +10,3 @@\r\n before\r\n-old\r\n+new\r\n+extra"
        let file = ChangedFile(path: "readme", status: "modified", additions: 2, deletions: 1, patch: patch)
        let excerpt = PatchExcerpt(file: file, citation: PatchReference(path: file.path, line: 12))
        #expect(excerpt.lines.last == "+extra")
        #expect(excerpt.addedNumbers == [3: 11, 4: 12])
        #expect(excerpt.anchor == 4)
        #expect(PatchExcerpt(file: file, citation: PatchReference(path: "other", line: 12)).anchor == nil)
    }

    @Test(arguments: [nil, "@@ -0,0 +1,2 @@\n+partial"])
    func absentOrPartialPatchesHaveNoInventedPositions(_ patch: String?) {
        let file = ChangedFile(path: "readme", status: "added", additions: 2, deletions: 0, patch: patch)
        let excerpt = PatchExcerpt(file: file, citation: PatchReference(path: file.path, line: 1))
        #expect(excerpt.lines.isEmpty == (patch == nil))
        #expect(excerpt.addedNumbers.isEmpty && excerpt.anchor == nil)
    }
}
