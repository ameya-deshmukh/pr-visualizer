import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct AgentSessionTests {
    @Test func samplesHaveCitedEvidenceWithoutAGitHubConnection() throws {
        let session = AgentSession(workspace: Workspace(examplesOnly: true))
        let item = try #require(session.current)
        #expect(item.pull.number == 482 && session.client == nil && session.sync == nil)
        #expect(item.brief?.matches(session.files ?? []) == true)
        session.snooze(until: .distantFuture)
        #expect(session.current?.id != item.id && session.queue.snoozes[item.revision] != nil)
    }

    @Test func aNewBaseCannotReuseOldEvidence() throws {
        let session = AgentSession(workspace: Workspace(examplesOnly: true))
        let item = try #require(session.current)
        session.accept(InboxSnapshot(pulls: [item.pull], facts: [item.id: InboxFacts(baseSHA: "new")]))
        #expect(session.files == nil && session.patches.isEmpty)
        #expect(session.current?.evidenceKey != item.evidenceKey)
        #expect(session.analysisKey(item, .codex) != session.analysisKey(item, .claude))
    }
}
