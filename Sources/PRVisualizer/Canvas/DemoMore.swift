import Foundation
import PRCore

extension Demo {
    static let morePulls = [
        PullRequest(repository: "paperplane/editor", number: 479, title: "Make keyboard shortcuts discoverable",
                    author: "julian", base: "main", head: "feat/shortcuts", headSHA: "a14a15f",
                    updatedAt: .now.addingTimeInterval(-5_400), isDraft: true),
        PullRequest(repository: "paperplane/api", number: 126, title: "Fix empty search results for spaced queries",
                    author: "maya", base: "main", head: "fix/search", headSHA: "1c7d9a5",
                    updatedAt: .now.addingTimeInterval(-14_400), isDraft: false)
    ]

    static func moreFiles(for pull: PullRequest) -> [ChangedFile] {
        if pull.number == 479 {
            return [
                ChangedFile(path: "src/commands.ts", status: "modified", additions: 1, deletions: 1,
                            patch: "@@ -4 +4 @@\n-export const save = { run: saveDraft }\n+export const save = { run: saveDraft, shortcut: '⌘ S' }"),
                ChangedFile(path: "src/Menu.tsx", status: "modified", additions: 1, deletions: 1,
                            patch: "@@ -8 +8 @@\n-<Item>Save</Item>\n+<Item>Save <kbd>{save.shortcut}</kbd></Item>")
            ]
        }
        return [
            ChangedFile(path: "search/query.go", status: "modified", additions: 1, deletions: 1,
                        patch: "@@ -17 +17 @@\n-return index.Lookup(query)\n+return index.Lookup(strings.TrimSpace(query))"),
            ChangedFile(path: "search/query_test.go", status: "modified", additions: 1, deletions: 0,
                        patch: "@@ -21,0 +22 @@\n+assert.Equal(t, search(\"note\"), search(\" note  \"))")
        ]
    }

    static func moreVisualization(for pull: PullRequest, mode: VisualMode) -> Visualization {
        let shortcut = pull.number == 479
        let files = moreFiles(for: pull)
        let steps = [
            VisualStep(title: shortcut ? "Define the shortcut" : "Normalize the query",
                       detail: shortcut ? "The save command now carries a shortcut label. Check the label against the actual binding."
                         : "Whitespace is stripped before lookup. Check how the index handles a query made of spaces.",
                       priority: .medium, files: [files[0].path], dependsOn: []),
            VisualStep(title: shortcut ? "Show the key combo" : "Check equivalent inputs",
                       detail: shortcut ? "The menu renders the shortcut next to Save. Confirm the label fits narrow menus."
                         : "The regression test compares results with and without surrounding spaces.",
                       priority: .low, files: [files[1].path], dependsOn: [0])
        ]
        let summary = shortcut ? "Save now shows its keyboard shortcut in the menu." :
            "Search ignores leading and trailing whitespace before looking up a query."
        return Visualization(summary: summary, steps: steps)
    }
}
