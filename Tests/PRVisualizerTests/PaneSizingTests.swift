import SwiftUI
import Testing
@testable import PRVisualizer

struct PaneSizingTests {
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
