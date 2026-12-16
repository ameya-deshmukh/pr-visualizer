import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct WorkspaceRowTests {
    @Test func selectionAndCompactDensityKeepLongNamesWithinTheSidebar() {
        let pull = PullRequest(repository: "example/quite-a-long-repository-name-with-numbers",
                               number: 123456, title: String(repeating: "A change with a long title ", count: 8),
                               author: String(repeating: "name", count: 10), base: "main", head: "draft",
                               headSHA: String(repeating: "f", count: 40), updatedAt: .distantPast, isDraft: true)

        func height(active: Bool, compact: Bool) -> CGFloat {
            let row = WorkspaceRow(pull: pull, active: active) {}
                .frame(width: 255).environment(\.studio, StudioTheme(compact: compact))
            return NSHostingView(rootView: row).fittingSize.height
        }
        let regular = height(active: false, compact: false)
        let compact = height(active: false, compact: true)
        #expect(regular == height(active: true, compact: false))
        #expect(compact == height(active: true, compact: true))
        #expect(compact > 48 && compact < regular && regular <= 116)
    }
}
