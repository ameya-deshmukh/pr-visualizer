import SwiftUI
import Testing
@testable import PRVisualizer

struct PaneSizingTests {
    @MainActor @Test func readingControlsFitAttachmentsAndRespectTheAvailableScreen() {
        let reader = ReaderSize(name: "replies", width: 370, height: 380)
        let available = CGSize(width: 580, height: 480)
        let small = reader.size(step: -1, expanded: false, available: available)
        let large = reader.size(step: 1, expanded: false, available: available)
        let thumbnailRow = 4 * 68 + 3 * 10
        let paddedWidth = CGFloat(thumbnailRow + 36)
        #expect(small.width >= paddedWidth)
        #expect(small.width < 370)
        #expect(large.width > 370)
        #expect(large.height > 380)
        #expect(reader.size(step: -1, expanded: true, available: available) == available)
        #expect(reader.size(step: -1, expanded: false, available: available) == small)
    }

    @Test func chatDiagramOpensWithinTheCurrentDisplay() {
        let available = CGSize(width: 1280, height: 680)
        #expect(PaneSize.diagram(width: 0, height: 0, available: available) == CGSize(width: 960, height: 680))
        #expect(PaneSize.diagram(width: 2500, height: 1200, available: available) == available)
        #expect(PaneSize.diagram(width: 8, height: 1, available: available) == PaneSize.diagramMinimum)
        #expect(PaneSize.diagram(width: 766, height: 515, available: available) == CGSize(width: 766, height: 515))
    }

    @Test func tutorLeavesRoomForChatAndDiagram() {
        #expect(PaneSize.tutor(10, width: 928, gap: 12).value == 296)
        #expect(PaneSize.tutor(850, width: 928, gap: 12).value == 360)
        #expect(PaneSize.tutor(850, width: 1600, gap: 12).value == 850)
        #expect(PaneSize.tutor(0, width: 1600, gap: 12).value == 410)
    }

    @Test func chatReservesTheComposerAndSpaceForTheDiagram() {
        func height(_ preference: Double, controls: CGFloat, transcript: CGFloat) -> CGFloat {
            PaneSize.chat(preference, height: 460, controls: controls, transcript: transcript).value
        }
        #expect(height(0, controls: 120, transcript: 0) == 120)
        #expect(height(0, controls: 120, transcript: 230) == 230)
        #expect(height(10, controls: 194, transcript: 230) == 250)
        #expect(height(520, controls: 194, transcript: 230) == 340)
        #expect(height(88, controls: 300, transcript: 230) == 356)
    }

    @Test func narrowingDoesNotOverwriteCustomSize() {
        let preferred = 470.0
        func sidebar(_ width: CGFloat) -> PaneSize {
            PaneSize(preferred, automatic: 275, minimum: 238, maximum: width - 685)
        }
        #expect(sidebar(1600).value == CGFloat(preferred))
        #expect(sidebar(960).value == 275)
        #expect(sidebar(1600).value == CGFloat(preferred))
    }

    @Test func invalidSizesUseAutomaticAndTransientBoundsStayValid() {
        for preference in [0, -1, .infinity, Double.nan] {
            let pane = PaneSize(preference, automatic: 320, minimum: 200, maximum: 520)
            #expect(pane.value == 320)
        }
        #expect(PaneSize(0, automatic: 320, minimum: 200, maximum: -1).value == 0)
        #expect(PaneSize(0, automatic: 320, minimum: 200, maximum: 160).value == 160)
    }

    @Test func draggingUsesOriginalSizeAndStopsAtBothEdges() {
        let pane = PaneSize(300, automatic: 275, minimum: 238, maximum: 440)
        #expect(pane.adjusted(from: 300, by: -100) == 238)
        #expect(pane.adjusted(from: 300, by: 500) == 440)
        #expect(pane.adjusted(from: 300, by: 12) == 312)
    }
}
