import SwiftUI
import Testing
@testable import PRVisualizer

@MainActor
struct InboxLayoutTests {
    @Test func allFourQueuesFitTheMinimumSidebarWithoutWrapping() {
        for tab in InboxSplit.allCases {
            let tabs = InboxTabs(selected: tab, counts: [112, 127, 215, 454]) { _ in }
            let normal = NSHostingView(rootView: tabs.fixedSize()).fittingSize
            let compact = NSHostingView(rootView: tabs.environment(\.studio, StudioTheme(compact: true)).fixedSize()).fittingSize
            #expect(normal.width <= 336 - 28)
            #expect(compact.width <= 336 - 28)
            #expect(compact.height < normal.height)
        }
    }
}
