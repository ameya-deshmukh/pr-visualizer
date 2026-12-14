import PRCore

extension Demo {
    static func eagleMap(for pull: PullRequest) -> RepositoryMap {
        if pull.repository == "paperplane/api" {
            return RepositoryMap(planes: [
                .init("Search request", [.init("Search field", .input), .init("Query", .route)]),
                .init("Lookup", [.init("Index", .database), .init("Results", .screen)])
            ], origin: .sample)
        }
        return RepositoryMap(planes: [
            .init("Editor", [.init("Tab A", .screen), .init("Menu", .file), .init("Commands", .input)]),
            .init("Drafts", [.init("Autosave", .clock), .init("Storage", .database)]),
            .init("Sync", [.init("Channel", .connection), .init("Revision guard", .checks)]),
            .init("Other window", [.init("Tab B", .screen), .init("Local edits", .file)])
        ], origin: .sample)
    }

    static func eagleStory(for pull: PullRequest) -> EagleScenario {
        let paths = files(for: pull).map(\.path)
        switch pull.number {
        case 479:
            let start = EagleScenario.Step(0, "Open the menu", "Tab A", "A writer wants to save a draft from the keyboard.")
            return EagleScenario(
                title: "Can the writer discover the shortcut for Save?",
                setup: "A writer has the editor open and looks in the menu for a shortcut.",
                edgeCase: "A shortcut label can disagree with the actual binding. Try the keys to confirm.",
                change: "The menu reads the shortcut from the Save command. This patch changes what the writer sees.",
                before: [start,
                         .init(2, "Read the command", "saveDraft", "The command only describes how to save."),
                         .init(1, "Render the menu", "Save", "The writer has to guess the keys.")],
                after: [start,
                        .init(2, "Read the command", "⌘ S", "The command now includes its shortcut."),
                        .init(1, "Render the shortcut", "Save  ⌘ S", "The keys appear alongside the action.")],
                files: paths)
        case 126:
            let start = EagleScenario.Step(0, "Paste a word", "“ note  ”", "The copied text includes three extra spaces.")
            return EagleScenario(
                title: "Why does pasting a search return nothing?",
                setup: "An exact-match index contains “note”. The pasted query includes spaces on both sides.",
                edgeCase: "An input made entirely of spaces becomes empty. How does the index handle that?",
                change: "Trimming the edges makes the pasted word match the same key as a typed word.",
                before: [start,
                         .init(1, "Forward the query", "“ note  ”", "The request passes through unchanged."),
                         .init(2, "Look up the exact key", "miss", "The spaces are part of the key."),
                         .init(3, "Show the result", "No match", "The existing note stays hidden.")],
                after: [start,
                        .init(1, "Trim both ends", "“note”", "The query loses its outer spaces."),
                        .init(2, "Look up the exact key", "hit", "The cleaned key matches the index entry."),
                        .init(3, "Show the result", "Note found", "The same paste now locates the note.")],
                files: paths)
        default:
            let start = EagleScenario.Step(0, "Edit the draft", "Tuesday", "Change the meeting day in Tab A and wait for autosave.")
            return EagleScenario(
                title: "Will the other tab show the new meeting day?",
                setup: "Two tabs show Monday. Tab A changes the day to Tuesday while Tab B stays open.",
                edgeCase: "If someone is typing in Tab B, its unsaved edits must survive the incoming update.",
                change: "After saving, Tab A broadcasts the draft. Tab B accepts it only for the same draft, a newer save and no local edits.",
                before: [start,
                         .init(3, "Save the new day", "Tuesday", "Autosave passes the edit to storage."),
                         .init(4, "Finish the write", "saved", "Storage has the latest text. No message reaches the other tab."),
                         .init(7, "Check the open tab", "Monday", "Tab B still shows its old copy.")],
                after: [start,
                        .init(3, "Stamp the edit", "10:05", "Autosave adds the save time to the draft."),
                        .init(4, "Wait for storage", "saved", "The write succeeds before the edit is shared."),
                        .init(5, "Notify other tabs", "Tuesday · 10:05", "The draft channel delivers the saved copy to Tab B."),
                        .init(6, "Check for conflicts", "clean · 10:00", "This tab has the same draft, an older copy and no unsaved edits."),
                        .init(7, "Load the new day", "Tuesday", "Both open tabs now show the new day.")],
                files: paths)
        }
    }
}
