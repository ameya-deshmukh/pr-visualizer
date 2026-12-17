import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct ReviewControlsTests {
    @Test(arguments: [false, true])
    func diagramEditorFitsSharingSpaceWithTheTutor(compact: Bool) throws {
        struct Editor: View {
            @FocusState private var editing: Bool
            let workspace: Workspace
            let visual: VisualResult
            var body: some View { DiagramEditBar(workspace: workspace, visual: visual, editing: $editing) }
        }
        let workspace = Workspace(examplesOnly: true)
        workspace.refresh()
        workspace.diagramRequest = "Show a concrete example"
        let bar = Editor(workspace: workspace, visual: try #require(workspace.visual))
            .frame(width: 556)
            .environment(\.studio, StudioTheme(compact: compact))
        let height = NSHostingView(rootView: bar).fittingSize.height
        #expect(height >= 28 && height <= (compact ? 42 : 48))
        workspace.diagramRequest = String(repeating: "try another example ", count: 40)
        #expect(NSHostingView(rootView: bar).fittingSize.height == height)
        #expect(!workspace.revising && workspace.generated == nil)
    }

    @Test func expandedComposerShowsMoreLinesWithoutChangingTheQuestion() {
        let state = Workspace(examplesOnly: true)
        let draft = String(repeating: "What happens to the unsaved edit?\n", count: 10)
        state.questions.question = draft
        func height() -> CGFloat {
            let field = QuestionField(workspace: state, placeholder: "Ask").frame(width: 320)
            return NSHostingView(rootView: field).fittingSize.height
        }
        let normal = height()
        state.expandedPane = .chat
        #expect(height() > normal)
        state.expandedPane = nil
        #expect(height() == normal && state.questions.question == draft)
    }

    @Test func expandingBeforeTheFirstReplyKeepsBothDraftsUntilThePRChanges() throws {
        let state = Workspace(examplesOnly: true)
        state.refresh()
        let selection = DiagramSelection(text: "What does Tab B show?", context: "Draft sync", files: [])
        state.questions.select(selection)
        state.questions.question = "Which title survives?"
        state.tutor.show(selection: selection)
        state.tutor.draft = "Friday"
        let bar = ExplanationBar(workspace: state, selection: selection, availableHeight: 480) { _ in }
            .frame(width: 556).environment(state.questions)
        state.expandedPane = .chat
        #expect(NSHostingView(rootView: bar).fittingSize.height == 480)
        state.expandedPane = .tutor
        state.expandedPane = .diagram
        state.expandedPane = nil
        #expect(state.questions.selection == selection && state.tutor.presented)
        #expect(state.questions.question == "Which title survives?" && state.tutor.draft == "Friday")
        #expect(!state.questions.asking && !state.tutor.busy)
        state.expandedPane = .tutor
        let next = try #require(state.pulls.last)
        state.select(next)
        #expect(state.expandedPane == nil && !state.tutor.presented && state.questions.selection == nil)
    }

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
