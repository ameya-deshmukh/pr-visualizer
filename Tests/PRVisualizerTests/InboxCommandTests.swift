import AppKit
import Testing
@testable import PRVisualizer

@MainActor
struct InboxCommandTests {
    @Test func palettePrioritizesExactShortcutsOverPartialNameMatches() {
        #expect(InboxCommand.matches("d").first == .diff)
        #expect(InboxCommand.matches("visualization") == [.visualize])
        #expect(InboxCommand.matches("socratic") == [.tutor])
        #expect(InboxCommand.matches("mark ready") == [.markReady])
        #expect(shortcut("m") == .markReady)
        #expect(shortcut("m", typing: true) == nil)
        #expect(InboxCommand.matches("no match").isEmpty)
    }

    func shortcut(_ text: String, keyCode: UInt16 = 0, mods: NSEvent.ModifierFlags = [],
                  typing: Bool = false, repeatKey: Bool = false) -> InboxCommand? {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods,
                                     timestamp: 0, windowNumber: 0, context: nil, characters: text,
                                     charactersIgnoringModifiers: text, isARepeat: repeatKey, keyCode: keyCode)!
        return InboxCommand.shortcut(event, typing: typing)
    }

    @Test func textAndUnrelatedModifiersCannotTriggerSingleKeyActions() {
        #expect(shortcut("r") == .changes)
        #expect(shortcut("t") == .tutor)
        #expect(shortcut("t", typing: true) == nil)
        #expect(shortcut("r", typing: true) == nil)
        #expect(shortcut("r", mods: .command) == .refresh)
        #expect(shortcut("a", mods: .option) == nil)
        #expect(shortcut("?", mods: .shift) == .commands)
        #expect(shortcut("\r", keyCode: 36, mods: .command) == nil)
        #expect(shortcut("\r", keyCode: 36, typing: true) == nil)
        #expect(shortcut("s", repeatKey: true) == nil)
        #expect(shortcut("j", repeatKey: true) == .next)
        #expect(Set(InboxCommand.allCases.map(\.key)).count == InboxCommand.allCases.count)
    }
}
