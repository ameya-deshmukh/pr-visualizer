import PRCore
import SwiftUI
import UniformTypeIdentifiers

/// A plain text field whose field editor also accepts screenshots from the Mac pasteboard.
struct QuestionField: NSViewRepresentable {
    let workspace: Workspace
    let placeholder: String
    private var lines: Int { workspace.expandedPane == .chat ? 8 : 3 }

    func makeNSView(context: Context) -> Field {
        let field = Field()
        if workspace.harness == .codex {
            let cell = ImageCell(textCell: "")
            cell.editor.attachments = workspace.questions.attachments
            field.cell = cell
        }
        field.workspace = workspace
        field.delegate = field
        field.isEditable = true
        field.isSelectable = true
        field.controlSize = .large
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.cell?.wraps = true
        field.maximumNumberOfLines = lines
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: Field, context: Context) {
        field.isEnabled = context.environment.isEnabled
        if field.maximumNumberOfLines != lines {
            field.maximumNumberOfLines = lines
            field.invalidateIntrinsicContentSize()
        }
        field.placeholderString = placeholder
        if field.stringValue != workspace.questions.question { field.stringValue = workspace.questions.question }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView field: Field, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0, let font = field.font else { return nil }
        let bounds = (field.stringValue as NSString).boundingRect(
            with: CGSize(width: max(1, width - 4), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font]
        )
        let line = ceil(font.ascender - font.descender + font.leading)
        return CGSize(width: width, height: max(line, min(ceil(bounds.height), CGFloat(lines) * line)))
    }

    final class Field: NSTextField, NSTextFieldDelegate {
        weak var workspace: Workspace?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isEnabled, let window = self.window else { return }
                window.makeFirstResponder(self)
            }
        }

        func controlTextDidChange(_ notification: Notification) {
            workspace?.questions.question = stringValue
            invalidateIntrinsicContentSize()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            guard let workspace, command == #selector(NSResponder.insertNewline(_:)) else { return false }
            workspace.questions.ask(in: workspace)
            return true
        }
    }

    private final class ImageCell: NSTextFieldCell {
        let editor = ImageEditor()
        override func fieldEditor(for controlView: NSView) -> NSTextView? {
            editor.isFieldEditor = true
            return editor
        }
    }

    final class ImageEditor: NSTextView {
        weak var attachments: ChatAttachments?
        static let imageTypes = ChatImage.formats.map { NSPasteboard.PasteboardType($0.identifier) }

        override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
            [.fileURL] + Self.imageTypes + super.readablePasteboardTypes
        }

        override func readSelection(from board: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
            guard let attachments else { return super.readSelection(from: board, type: type) }
            if type == .fileURL,
               let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
               !urls.isEmpty {
                attachments.add(files: urls)
                return true
            }
            if Self.imageTypes.contains(type), let data = board.data(forType: type) {
                attachments.add(data: data)
                return true
            }
            return super.readSelection(from: board, type: type)
        }
    }
}
