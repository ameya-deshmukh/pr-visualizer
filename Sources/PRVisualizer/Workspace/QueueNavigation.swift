import SwiftUI

struct QueueControls: View {
    let state: Workspace
    @Binding var request: ActionRequest?

    var body: some View {
        HStack(spacing: 4) {
            QueueNavigation(state: state)
            PullActionButton(state: state, request: $request)
        }
        .padding(.horizontal, 4)
        .fixedSize()
    }
}

struct QueueNavigation: View {
    let state: Workspace

    var body: some View {
        let list = state.visiblePulls
        if list.count > 1, let index = list.firstIndex(where: { $0.id == state.selected?.id }) {
            ReviewPager(index: index, count: list.count, item: .pullRequest,
                        usesArrowKeys: state.mode == .sketchbook, move: state.moveSelection)
                .disabled(state.applying)
        }
    }
}
