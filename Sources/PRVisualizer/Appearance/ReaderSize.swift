import SwiftUI

struct ReaderSize: DynamicProperty {
    let name: String
    let width: CGFloat
    let height: CGFloat
    @State private var step = 0
    @State private var expanded = false

    func size(step: Int, expanded: Bool, available: CGSize) -> CGSize {
        let scale = expanded ? 1.65 : 1 + CGFloat(step) * 0.15
        return CGSize(width: min(available.width, max(350, (width * scale).rounded())),
                      height: min(available.height, (height * scale).rounded()))
    }

    @MainActor private var available: CGSize {
        let screen = NSApp.keyWindow?.screen ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return CGSize(width: width, height: height) }
        return CGSize(width: max(320, frame.width - 64), height: max(280, frame.height - 120))
    }

    @MainActor var current: CGSize { size(step: step, expanded: expanded, available: available) }

    @MainActor var controls: some View {
        HStack(spacing: 1) {
            IconButton(title: "Shrink \(name)", systemImage: "minus", size: 24) { step -= 1 }
                .disabled(expanded || step <= -1).help("Make \(name) smaller")
            IconButton(title: "Enlarge \(name)", systemImage: "plus", size: 24) { step += 1 }
                .disabled(expanded || step >= 3 || current == available).help("Make \(name) larger")
            ExpandButton(name: name, expanded: expanded) { expanded.toggle() }
        }
        .foregroundStyle(.secondary)
        .fixedSize()
        .contextMenu {
            Button("Reset size") { step = 0; expanded = false }
        }
    }
}

extension View {
    func readerPopover(_ reader: ReaderSize, title: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(verbatim: title).font(.headline).lineLimit(2).help(title)
                Spacer(minLength: 0)
                reader.controls
            }
            .padding(.horizontal, 16).padding(.top, 12)
            self
        }.readerFrame(reader)
    }

    func readerFrame(_ reader: ReaderSize) -> some View {
        let size = reader.current
        return frame(width: size.width, height: size.height)
    }
}
