import PRCore

extension Demo {
    static func sketchbook(for pull: PullRequest) -> Sketchbook {
        switch pull.number {
        case 482:
            Sketchbook(
                topic: "Draft sync", question: "What does the other tab see when you save?",
                start: .init(.tabs, "Tuesday", "Save in tab A"),
                before: .init("Tab A saves the new draft to storage. Tab B gets no signal to refresh its copy.",
                              action: .init(.database, "Tuesday", "Write to storage"),
                              outcome: .init(.window, "Monday", "Tab B stays stale", mark: .cross)),
                after: .init("Tab A broadcasts the saved draft. Tab B loads it only if it’s newer and there are no unsaved edits.",
                             action: .init(.broadcast, "Tuesday", "Send the update"),
                             outcome: .init(.window, "Tuesday", "Tab B catches up", mark: .check)),
                example: "Change a meeting from `Monday` to `Tuesday` in one tab. The other tab now shows `Tuesday` too. If you’re typing `Friday` there, your edit stays put.",
                files: ["src/editor/autosave.ts", "src/drafts/channel.ts", "src/editor/receive.ts"]
            )
        case 479:
            Sketchbook(
                topic: "Keyboard shortcuts", question: "Where can you find the shortcut for Save?",
                start: .init(.window, "File", "Open the menu"),
                before: .init("The menu lists the command by name. You have to look elsewhere for the keys.",
                              action: .init(.menu, "Save", "Find Save"),
                              outcome: .init(.keys, "?", "Guess the shortcut", mark: .question)),
                after: .init("The Save command carries its shortcut label, so the menu can display both together.",
                             action: .init(.menu, "Save   ⌘ S", "See the keys"),
                             outcome: .init(.keys, "⌘ S", "Learn the shortcut", mark: .check)),
                example: "Open the menu while editing a draft. The same `Save` row now shows `⌘ S`. This change adds the hint. The patch doesn’t show a new key binding.",
                files: ["src/commands.ts", "src/Menu.tsx"]
            )
        default:
            Sketchbook(
                topic: "Search queries", question: "Can one stray space hide a search result?",
                start: .init(.search, " note ", "Paste “ note ”"),
                before: .init("The index gets the text exactly as typed. Extra spaces can send a lookup to a different key.",
                              action: .init(.terminal, "“ note ”", "Keep both spaces"),
                              outcome: .init(.window, "“ note ”", "A different key", mark: .alert)),
                after: .init("Search strips whitespace from both ends before looking up the query. Spaces inside a phrase stay intact.",
                             action: .init(.filter, "note", "Trim the edges"),
                             outcome: .init(.window, "“note”", "The same key", mark: .check)),
                example: "Searching for ` note ` now returns the same results as `note`. The new test compares the two searches directly.",
                files: ["search/query.go", "search/query_test.go"]
            )
        }
    }
}
