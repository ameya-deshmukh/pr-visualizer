import Foundation
import PRCore

enum Demo {
    static let pulls = [
        PullRequest(repository: "paperplane/editor", number: 482, title: "Keep drafts in sync across tabs",
                    author: "nora", base: "main", head: "feat/draft-sync", headSHA: "f5dc842",
                    updatedAt: .now.addingTimeInterval(-840), isDraft: false,
                    body: "Share saved edits between tabs without overwriting unsaved work.")
    ] + morePulls

    static func files(for pull: PullRequest) -> [ChangedFile] {
        guard pull.number == 482 else { return moreFiles(for: pull) }
        return [
            ChangedFile(path: "src/drafts/draft.ts", status: "modified", additions: 2, deletions: 1, patch: """
                @@ -1 +1,2 @@
                -export type Draft = { id: string; text: string }
                +export type Draft = { id: string; text: string; savedAt: number }
                +export const stamp = (id: string, text: string): Draft => ({ id, text, savedAt: Date.now() })
                """),
            ChangedFile(path: "src/drafts/channel.ts", status: "added", additions: 1, deletions: 0, patch: """
                @@ -0,0 +1 @@
                +export const drafts = new BroadcastChannel("drafts")
                """),
            ChangedFile(path: "src/editor/autosave.ts", status: "modified", additions: 5, deletions: 1, patch: """
                @@ -1,4 +1,8 @@
                +import { stamp } from "../drafts/draft"
                +import { drafts } from "../drafts/channel"
                 import { store } from "./storage"
                 export async function save(id: string, text: string) {
                -  await store({ id, text })
                +  const draft = stamp(id, text)
                +  await store(draft)
                +  drafts.postMessage(draft)
                 }
                """),
            ChangedFile(path: "src/editor/receive.ts", status: "added", additions: 8, deletions: 0, patch: """
                @@ -0,0 +1,8 @@
                +import { drafts } from "../drafts/channel"
                +import { editor } from "./session"
                +
                +drafts.onmessage = ({ data }) => {
                +  if (editor.dirty || data.id !== editor.id) return
                +  if (data.savedAt <= editor.savedAt) return
                +  editor.load(data)
                +}
                """),
            ChangedFile(path: "tests/draft-sync.spec.ts", status: "added", additions: 8, deletions: 0, patch: """
                @@ -0,0 +1,8 @@
                +import { test, expect } from "./fixtures"
                +
                +test("preserves unsaved text", async ({ tabs }) => {
                +  const [a, b] = await tabs.openDraft("notes")
                +  await b.type("work in progress")
                +  await a.save("published")
                +  await expect(b.body).toHaveText("work in progress")
                +})
                """)
        ]
    }

    static func visualization(for pull: PullRequest, mode: VisualMode) -> VisualResult {
        let summary: String
        switch mode {
        case .eagle: return .eagle(eagleMap(for: pull), eagleStory(for: pull))
        case .sketchbook: return .sketchbook(sketchbook(for: pull))
        case .flow: summary = "Saved drafts now reach other tabs. Tabs with unsaved edits keep their local text."
        case .impact: summary = "Start with the merge guard. A tab with unsaved edits drops incoming updates."
        case .walkthrough: summary = "Follow one save from the editor to a second tab, then check the conflict test."
        }
        guard pull.number == 482 else { return .steps(moreVisualization(for: pull)) }
        return .steps(Visualization(summary: summary, steps: [
            VisualStep(title: "Stamp drafts", detail: "Each save gets a timestamp so other tabs can tell which copy is newer. Two saves in the same millisecond can still tie.",
                       priority: .medium, files: ["src/drafts/draft.ts"], dependsOn: []),
            VisualStep(title: "Send updates", detail: "Autosave waits for storage to succeed before broadcasting the draft. A failed save stays local.",
                       priority: .low, files: ["src/editor/autosave.ts", "src/drafts/channel.ts"], dependsOn: [0]),
            VisualStep(title: "Protect edits", detail: "The receiving tab ignores older saves and skips updates while its editor is dirty. Check whether it should replay skipped updates when the editor becomes clean.",
                       priority: .high, files: ["src/editor/receive.ts", "src/drafts/channel.ts", "src/drafts/draft.ts"], dependsOn: [0]),
            VisualStep(title: "Test conflicts", detail: "The browser test types into one tab and saves in another. It checks that local text survives, but could pass before the message arrives.",
                       priority: .medium, files: ["tests/draft-sync.spec.ts"], dependsOn: [1, 2])
        ]))
    }
}
