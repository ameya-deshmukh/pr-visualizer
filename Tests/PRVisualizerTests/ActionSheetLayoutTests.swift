import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct ActionSheetLayoutTests {
    @Test(arguments: [false, true])
    func longBranchesAndWarningsStayWithinTheMinimumWindow(compact: Bool) {
        let branch = String(repeating: "very-long-component/", count: 48) + "main"
        let pull = PullRequest(repository: "sample/editor", number: 123456,
                               title: String(repeating: "Preserve local edits ", count: 10),
                               author: "sample", base: "main", head: branch, headSHA: String(repeating: "a", count: 40),
                               updatedAt: .distantPast, isDraft: false)
        for status in [MergeTarget.State.behind, .unstable, .conflicts, .blocked] {
            let target = MergeTarget(pull: pull, baseSHA: String(repeating: "b", count: 40),
                                     sameRepository: true, state: status)
            let sheet = PullActionSheet(state: Workspace(examplesOnly: true), target: target)
                .environment(\.studio, StudioTheme(compact: compact))
            let size = NSHostingView(rootView: sheet).fittingSize
            #expect(size.width == 540 && size.height < 540)
        }
    }
}
