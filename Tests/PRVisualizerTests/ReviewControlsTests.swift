import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct ReviewControlsTests {
    @Test(arguments: [false, true])
    func widestToolbarFitsMinimumWindow(compact: Bool) throws {
        let workspace = Workspace(examplesOnly: true)
        workspace.refresh()
        workspace.mode = .eagle
        workspace.harness = .claude
        let toolbar = Review(state: workspace, pull: try #require(workspace.selected))
            .controls(illustrated: true)
            .environment(\.studio, StudioTheme(compact: compact))
        let size = NSHostingView(rootView: toolbar).fittingSize
        let available = 960 - 275 - 1 - 2 * (compact ? 10 : 16)
        #expect(size.width <= CGFloat(available))
        #expect(size.height >= 28 && size.height <= 46)
    }
}
