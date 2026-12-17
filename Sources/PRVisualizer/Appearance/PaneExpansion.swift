import SwiftUI

enum ReviewPane: String {
    case diagram, chat, tutor
}

struct ExpandButton: View {
    let name: String
    let expanded: Bool
    let toggle: () -> Void

    var body: some View {
        let title = expanded ? "Restore \(name)" : "Expand \(name)"
        IconButton(title: title, systemImage: expanded
                   ? "arrow.down.right.and.arrow.up.left"
                   : "arrow.up.left.and.arrow.down.right", action: toggle)
            .foregroundStyle(.secondary)
            .help(title)
    }
}

struct ReviewExpandButton: View {
    let workspace: Workspace
    let pane: ReviewPane

    var body: some View {
        let expanded = workspace.expandedPane == pane
        ExpandButton(name: pane.rawValue, expanded: expanded) {
            workspace.expandedPane = expanded ? nil : pane
        }
        .keyboardShortcut(expanded ? .cancelAction : nil)
    }
}

extension View {
    func concealed(_ hidden: Bool, along axis: Axis, size: CGFloat) -> some View {
        frame(width: hidden && axis == .horizontal ? size : nil,
              height: hidden && axis == .vertical ? size : nil)
            .frame(width: hidden && axis == .horizontal ? 0 : nil,
                   height: hidden && axis == .vertical ? 0 : nil)
            .clipped()
            .opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .disabled(hidden)
            .accessibilityHidden(hidden)
    }
}
