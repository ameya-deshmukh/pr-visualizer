import SwiftUI

struct ReviewMenu<Options: View>: View {
    let title: String
    var icon: String?
    @ViewBuilder let options: () -> Options

    var body: some View {
        Menu(content: options) {
            if let icon {
                Label(title, systemImage: icon)
            } else {
                Text(verbatim: title)
            }
        }
        .menuStyle(.borderlessButton).menuIndicator(.visible)
        .fontWeight(.medium).fixedSize().frame(minHeight: 28)
    }
}

struct ReviewPager: View {
    enum Item: String { case pullRequest = "pull request", step }

    let index: Int
    let count: Int
    let item: Item
    var usesArrowKeys = true
    let move: (Int) -> Void

    var body: some View {
        let previous = "Previous \(item.rawValue)"
        let next = "Next \(item.rawValue)"
        HStack(spacing: 2) {
            IconButton(title: previous, systemImage: "chevron.left") { move(-1) }
                .disabled(index == 0)
                .keyboardShortcut(usesArrowKeys ? KeyboardShortcut(.leftArrow, modifiers: .option) : nil)
                .help(previous + (usesArrowKeys ? " (⌥←)" : " (⌘[)"))
            PageCount(index: index, count: count)
            IconButton(title: next, systemImage: "chevron.right") { move(1) }
                .disabled(index + 1 >= count)
                .keyboardShortcut(usesArrowKeys ? KeyboardShortcut(.rightArrow, modifiers: .option) : nil)
                .help(next + (usesArrowKeys ? " (⌥→)" : " (⌘])"))
        }
        .fixedSize()
        .accessibilityElement(children: .contain)
    }
}

struct PageCount: View {
    let index: Int
    let count: Int

    var body: some View {
        // Reserve both digit columns so the arrows stay put across 9 → 10.
        Text("\(count) / \(count)").hidden()
            .overlay { Text("\(index + 1) / \(count)") }
            .font(.callout.weight(.medium)).monospacedDigit().fixedSize()
    }
}

struct IconButton: View {
    let title: String
    let systemImage: String
    var size: CGFloat = 28
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: size, height: size)
                .background(.primary.opacity(enabled && hovered ? 0.08 : 0), in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .onHover { hovered = $0 }
    }
}
