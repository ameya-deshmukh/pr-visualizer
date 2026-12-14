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
            let start = EagleScenario.Step(0, "Open the menu", "Tab A", "A writer wants to save a draft from the keyboard.", [
                .init(0, "open", "File menu", .call),
                .init(0, "request item", "Save", .send)
            ])
            return EagleScenario(
                title: "Can the writer discover the shortcut for Save?",
                setup: "A writer has the editor open and looks in the menu for a shortcut.",
                edgeCase: "A shortcut label can disagree with the actual binding. Try the keys to confirm.",
                change: "The menu reads the shortcut from the Save command. This patch changes what the writer sees.",
                before: [start,
                         .init(2, "Read the command", "saveDraft", "The command only describes how to save.", [
                             .init(1, "read command", "saveDraft", .call),
                             .init(1, "shortcut label", "missing", .check)
                         ]),
                         .init(1, "Render the menu", "Save", "The writer has to guess the keys.", [
                             .init(0, "draw label", "Save", .write),
                             .init(0, "show item", "Save", .reply)
                         ])],
                after: [start,
                        .init(2, "Read the command", "⌘ S", "The command now includes its shortcut.", [
                            .init(1, "read command", "saveDraft", .call),
                            .init(1, "shortcut label", "⌘ S", .check)
                        ]),
                        .init(1, "Render the shortcut", "Save  ⌘ S", "The keys appear alongside the action.", [
                            .init(0, "draw label", "Save", .write),
                            .init(2, "format keys", "⌘ S", .write),
                            .init(0, "show item", "Save  ⌘ S", .reply)
                        ])],
                files: paths, parts: [
                    .init("Menu item", "Combines the command name and its optional shortcut label.", paths[1], "Item"),
                    .init("Save command", "Defines what runs when the user saves and which shortcut the menu should display.", paths[0], "saveDraft"),
                    .init("Key label", "Formats the shortcut hint beside the action. It does not bind the shortcut.", paths[1], "kbd")
                ])
        case 126:
            let start = EagleScenario.Step(0, "Paste a word", "“ note  ”", "The copied text includes three extra spaces.", [
                .init(0, "paste", "“ note  ”", .call),
                .init(0, "submit", "7 characters", .send)
            ])
            return EagleScenario(
                title: "Why does pasting a search return nothing?",
                setup: "An exact-match index contains “note”. The pasted query includes spaces on both sides.",
                edgeCase: "An input made entirely of spaces becomes empty. How does the index handle that?",
                change: "Trimming the edges makes the pasted word match the same key as a typed word.",
                before: [start,
                         .init(1, "Forward the query", "“ note  ”", "The request passes through unchanged.", [
                             .init(1, "read query", "“ note  ”", .call),
                             .init(1, "pass key", "“ note  ”", .send)
                         ]),
                         .init(2, "Look up the exact key", "miss", "The spaces are part of the key.", [
                             .init(2, "lookup", "“ note  ”", .call),
                             .init(2, "match key", "different", .check)
                         ]),
                         .init(3, "Show the result", "No match", "The existing note stays hidden.", [
                             .init(2, "return result", "no match", .reply)
                         ])],
                after: [start,
                        .init(1, "Trim both ends", "“note”", "The query loses its outer spaces.", [
                            .init(1, "read query", "“ note  ”", .call),
                            .init(1, "TrimSpace", "“note”", .write),
                            .init(1, "pass key", "“note”", .send)
                        ]),
                        .init(2, "Look up the exact key", "hit", "The cleaned key matches the index entry.", [
                            .init(2, "lookup", "“note”", .call),
                            .init(2, "match key", "equal", .check)
                        ]),
                        .init(3, "Show the result", "Note found", "The same paste now locates the note.", [
                            .init(2, "return result", "note found", .reply)
                        ])],
                files: paths, parts: [
                    .init("Search field", "Represents the text the user pasted, including spaces around the word.", paths[1], "search"),
                    .init("Query preparation", "Chooses which characters are passed to the index.", paths[0], "TrimSpace"),
                    .init("Search index", "Looks for an exact key in this example and returns the matching note.", paths[0], "Lookup")
                ])
        default:
            let start = EagleScenario.Step(0, "Edit the draft", "Tuesday", "Change the meeting day in Tab A and wait for autosave.", [
                .init(0, "edit", "Tuesday", .write),
                .init(0, "schedule save", "notes", .send)
            ])
            return EagleScenario(
                title: "Will the other tab show the new meeting day?",
                setup: "Two tabs show Monday. Tab A changes the day to Tuesday while Tab B stays open.",
                edgeCase: "If someone is typing in Tab B, its unsaved edits must survive the incoming update.",
                change: "After saving, Tab A broadcasts the draft. Tab B accepts it only for the same draft, a newer save and no local edits.",
                before: [start,
                         .init(3, "Save the new day", "Tuesday", "Autosave passes the edit to storage.", [
                             .init(1, "collect text", "Tuesday", .call),
                             .init(1, "submit draft", "no timestamp", .send)
                         ]),
                         .init(4, "Finish the write", "saved", "Storage has the latest text. No message reaches the other tab.", [
                             .init(3, "store", "Tuesday", .write),
                             .init(3, "confirm", "saved", .reply)
                         ]),
                         .init(7, "Check the open tab", "Monday", "Tab B still shows its old copy.", [
                             .init(6, "read copy", "Monday", .reply)
                         ])],
                after: [start,
                        .init(3, "Stamp the edit", "10:05", "Autosave adds the save time to the draft.", [
                            .init(1, "collect text", "Tuesday", .call),
                            .init(2, "stamp", "10:05", .write),
                            .init(1, "submit draft", "notes · 10:05", .send)
                        ]),
                        .init(4, "Wait for storage", "saved", "The write succeeds before the edit is shared.", [
                            .init(3, "store", "Tuesday", .write),
                            .init(3, "confirm", "saved", .reply)
                        ]),
                        .init(5, "Notify other tabs", "Tuesday · 10:05", "The draft channel delivers the saved copy to Tab B.", [
                            .init(1, "postMessage", "notes · 10:05", .send),
                            .init(4, "broadcast", "Tuesday", .send),
                            .init(5, "onmessage", "draft received", .call)
                        ]),
                        .init(6, "Check for conflicts", "clean · 10:00", "This tab has the same draft, an older copy and no unsaved edits.", [
                            .init(5, "dirty?", "no local edits", .check),
                            .init(5, "same draft?", "notes", .check),
                            .init(5, "newer?", "10:05 > 10:00", .check)
                        ]),
                        .init(7, "Load the new day", "Tuesday", "Both open tabs now show the new day.", [
                            .init(6, "load", "Tuesday", .write),
                            .init(6, "read copy", "Tuesday", .reply)
                        ])],
                files: paths, parts: [
                    .init("Tab A", "The user edits the original draft and initiates a save.", paths[2], "save"),
                    .init("Autosave", "Waits for storage to finish before telling other tabs about the edit.", paths[2], "postMessage"),
                    .init("Draft clock", "Marks a save with its creation time so other tabs can compare revisions.", paths[0], "stamp"),
                    .init("Storage", "Persists the draft before the change can be published.", paths[2], "store"),
                    .init("Draft channel", "Broadcasts each saved draft to other tabs on the same channel.", paths[1], "BroadcastChannel"),
                    .init("Revision guard", "Rejects a different draft, an older revision or an update that would overwrite local edits.", paths[3], "dirty"),
                    .init("Tab B", "Owns a separate copy of the draft. A newer message can replace its clean copy.", paths[3], "editor.load")
                ])
        }
    }
}
