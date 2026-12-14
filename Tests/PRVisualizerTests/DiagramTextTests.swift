import AppKit
import PRCore
import Testing
@testable import PRVisualizer

@MainActor
struct DiagramTextTests {
    @Test func selectionPreservesCodeIdentifiersAndUnicode() {
        let view = HighlightTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.string = "🌱  SessionPool/browser  opens a tab."
        for term in ["SessionPool", "browser", "  SessionPool/browser  ", "🌱"] {
            view.setSelectedRange((view.string as NSString).range(of: term))
            #expect(view.highlight == term.trimmingCharacters(in: .whitespaces))
        }
        view.setSelectedRange((view.string as NSString).range(of: "  "))
        #expect(view.highlight == nil)
        view.setSelectedRange(NSRange(location: 0, length: 0))
        #expect(view.highlight == nil)
    }

    @Test func onlyPairedCodeDelimitersAreInterpreted() {
        let text = DiagramText("Use `SessionPool` for [browser](https://example.org) `today",
                               font: .systemFont(ofSize: 13), inlineCode: true) {
            DiagramSelection(text: $0, context: "", files: [])
        }
        #expect(text.value.string == "Use SessionPool for [browser](https://example.org) `today")
        let range = (text.value.string as NSString).range(of: "browser")
        #expect(text.value.attribute(.link, at: range.location, effectiveRange: nil) == nil)
    }
}
