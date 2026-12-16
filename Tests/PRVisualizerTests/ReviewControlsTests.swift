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

    @Test(arguments: [false, true])
    func longQuestionLeavesRoomForTheDiagram(compact: Bool) {
        let workspace = Workspace(examplesOnly: true)
        workspace.refresh()
        workspace.mode = .eagle
        let phrase = String(repeating: "How are unsaved edits preserved? ", count: 18)
        let selection = DiagramSelection(text: phrase, context: "Sample", files: [])
        workspace.questions.select(selection)
        workspace.questions.question = phrase
        let panel = ExplanationBar(workspace: workspace, selection: selection, availableHeight: 480) { _ in }
            .frame(width: 652)
            .environment(workspace.questions)
            .environment(\.studio, StudioTheme(compact: compact))
        let size = NSHostingView(rootView: panel).fittingSize
        #expect(size.height > 80 && size.height < 240)
        #expect(!workspace.questions.canAsk && workspace.questions.question == phrase)
    }
}
