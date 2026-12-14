import SwiftUI

struct QueueNavigation: View {
    let state: Workspace

    var body: some View {
        let list = state.visiblePulls
        if list.count > 1, let index = list.firstIndex(where: { $0.id == state.selected?.id }) {
            HStack(spacing: 9) {
                Button("Previous pull request", systemImage: "chevron.left") { state.moveSelection(by: -1) }
                    .disabled(index == 0)
                    .keyboardShortcut(state.mode == .sketchbook ? KeyboardShortcut(.leftArrow, modifiers: .option) : nil)
                    .accessibilityLabel("Previous pull request").help("Previous pull request (⌘[)")
                Text("\(index + 1) / \(list.count)").font(.callout).monospacedDigit()
                Button("Next pull request", systemImage: "chevron.right") { state.moveSelection(by: 1) }
                    .disabled(index + 1 == list.count)
                    .keyboardShortcut(state.mode == .sketchbook ? KeyboardShortcut(.rightArrow, modifiers: .option) : nil)
                    .accessibilityLabel("Next pull request").help("Next pull request (⌘])")
            }
            .buttonStyle(.plain).labelStyle(.iconOnly).fixedSize()
            .accessibilityElement(children: .contain)
            .disabled(state.applying)
        }
    }
}
