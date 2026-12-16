import SwiftUI
import Testing
@testable import PRVisualizer

@MainActor
struct InboxLayoutTests {
    @Test func compactRowsMakeRoomForMorePullRequests() throws {
        let session = AgentSession(workspace: Workspace(examplesOnly: true))
        let item = try #require(session.current)
        let row = InboxRow(item: item, oneOwner: false, selected: true,
                           status: "Changes requested", priority: session.queue.priority(item))
            .frame(width: 316)
        let normal = NSHostingView(rootView: row).fittingSize
        let compact = NSHostingView(rootView: row.environment(\.studio, StudioTheme(compact: true))).fittingSize
        #expect(normal.height < 120)
        #expect(compact.height + 12 < normal.height)
    }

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
