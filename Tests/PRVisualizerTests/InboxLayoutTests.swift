import PRCore
import SwiftUI
import Testing
@testable import PRVisualizer

@MainActor
struct InboxLayoutTests {
    @Test func allVisualizationChoicesAndSnoozePresetsFitWithoutScrolling() {
        let visual = VisualOptions { _ in Issue.record("Unexpected selection") }
        let title = String(repeating: "Reschedule the job for a quieter time ", count: 10)
        let snooze = SnoozeOptions(title: title) { _ in Issue.record("Unexpected snooze") }
        #expect(NSHostingView(rootView: visual).fittingSize.height < 560)
        #expect(NSHostingView(rootView: snooze).fittingSize.height < 300)
    }

    @Test func allFiveActionsFitTheNarrowestReadingPane() throws {
        let session = SessionReviewTests().setup()
        let item = try #require(session.current)
        #expect(session.draft(.comment) != nil)
        let dock = InboxDock(session: session, item: item, enabled: { _ in true }, perform: { _ in }, activity: {})
        for compact in [true, false] {
            let view = dock.environment(\.studio, StudioTheme(compact: compact)).fixedSize()
            let size = NSHostingView(rootView: view).fittingSize
            #expect(size.width <= 960 - 336 - 12)
            #expect(size.height <= 64)
        }
    }

    @Test func fourCitationsWrapWithinTheNarrowestReadingPane() {
        let file = ChangedFile(path: "Sources/Projects/Editor/DocumentController.swift", status: "modified",
                               additions: 4, deletions: 0, patch: nil)
        func height(_ count: Int) -> CGFloat {
            let links = (1...count).map { PatchReference(path: file.path, line: $0) }
            let citations = InboxCitations(links: links, files: [file]) { _, _ in }
            return NSHostingView(rootView: citations.frame(width: 540)).fittingSize.height
        }
        #expect(height(2) == height(1))
        #expect(height(4) > height(2))
        #expect(height(4) < 52)
    }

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
