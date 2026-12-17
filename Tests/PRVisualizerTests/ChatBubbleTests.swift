import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct ChatBubbleTests {
    @Test(arguments: [false, true])
    func sendingDoesNotResizeWrappedMessages(compact: Bool) {
        let draft = String(repeating: "Where is this edit saved? ", count: 16)
        func height(_ text: String, pending: Bool) -> CGFloat {
            let bubble = SentMessage(text: text, pending: pending)
                .environment(\.studio, StudioTheme(compact: compact))
                .frame(width: 238)
            return NSHostingView(rootView: bubble).fittingSize.height
        }
        let sent = height(draft, pending: false)
        #expect(sent > height("Short", pending: false))
        #expect(height(draft, pending: true) == sent)
    }
}
