import PRCore
import SwiftUI

/// SwiftUI's selectable Text doesn't expose the selected range on macOS 14.
struct DiagramText: NSViewRepresentable {
    let value: NSAttributedString
    let focus: (String) -> DiagramSelection
    @Environment(DiagramQuestions.self) private var questions

    init(_ text: String, font: NSFont, color: NSColor = .labelColor, spacing: CGFloat = 2,
         tracking: CGFloat = 0, inlineCode: Bool = false, focus: @escaping (String) -> DiagramSelection) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = spacing
        let style: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color,
                                                    .paragraphStyle: paragraph, .kern: tracking]
        let result = NSMutableAttributedString()
        let parts = inlineCode ? text.components(separatedBy: "`") : [text]
        for (index, part) in parts.enumerated() {
            var attributes = style
            if !index.isMultiple(of: 2) {
                if index + 1 < parts.count {
                    attributes[.font] = NSFont.monospacedSystemFont(ofSize: font.pointSize * 0.88, weight: .regular)
                    attributes[.backgroundColor] = NSColor(SketchInk.start.wash.opacity(0.36))
                } else {
                    result.append(NSAttributedString(string: "`", attributes: style))
                }
            }
            result.append(NSAttributedString(string: part, attributes: attributes))
        }
        value = result
        self.focus = focus
    }

    func makeNSView(context: Context) -> HighlightTextView {
        let view = HighlightTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.delegate = view
        view.toolTip = "Highlight a word or phrase to ask about it"
        return view
    }

    func updateNSView(_ view: HighlightTextView, context: Context) {
        view.onHighlight = nil
        if !view.attributedString().isEqual(to: value) { view.textStorage?.setAttributedString(value) }
        let active = questions.selection
        if let text = view.highlight, focus(text) != active {
            view.setSelectedRange(NSRange(location: 0, length: 0))
        }
        view.onHighlight = { [questions, focus] text in questions.select(focus(text)) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: HighlightTextView, context: Context) -> CGSize? {
        let natural = ceil(value.size().width) + 1
        let width = max(1, min(proposal.width ?? natural, natural))
        let bounds = value.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                        options: [.usesLineFragmentOrigin, .usesFontLeading])
        return CGSize(width: width, height: ceil(bounds.height))
    }
}

final class HighlightTextView: NSTextView, NSTextViewDelegate {
    var onHighlight: ((String) -> Void)?
    private var dragging = false

    var highlight: String? {
        guard let range = Range(selectedRange(), in: string), !range.isEmpty else { return nil }
        let text = string[range].trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    override func mouseDown(with event: NSEvent) {
        // Wait until the drag ends before opening the bar and resizing the diagram.
        dragging = true
        super.mouseDown(with: event)
        dragging = false
        if let highlight { onHighlight?(highlight) }
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        if !dragging, let highlight { onHighlight?(highlight) }
    }
}
