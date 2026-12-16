import Foundation
import Testing
@testable import PRCore
@testable import PRVisualizer

@MainActor
struct AgentSessionTests {
    @Test func refreshingAnUnchangedRevisionRetriesUnavailableEvidenceAfterBackoff() throws {
        let session = AgentSession(workspace: Workspace(examplesOnly: true))
        let pull = try #require(session.current?.pull)
        let snapshot = InboxSnapshot(pulls: [pull])
        session.measurementError = "Unavailable"
        session.accept(InboxSnapshot(pulls: [pull], retryAfter: .distantFuture))
        #expect(session.retryEvidence == 0)
        session.accept(snapshot)
        #expect(session.retryEvidence == 1)
        session.measurementError = nil
        session.accept(snapshot)
        #expect(session.retryEvidence == 1)
    }

    @Test func openingAFullReviewKeepsQueueFocusAndRejectsUnknownRepositories() throws {
        let workspace = Workspace(examplesOnly: true)
        workspace.refresh()
        let session = AgentSession(workspace: workspace)
        session.queue.choose(.waiting)
        let pull = try #require(session.current?.pull)
        #expect(workspace.openFromInbox(pull, mode: .eagle))
        #expect(workspace.mode == .eagle && workspace.selected == pull)
        #expect(session.current?.pull == pull && session.queue.split == .waiting)
        #expect(!workspace.openFromInbox(TriageQueueTests().pull(1), mode: nil))
        #expect(workspace.selected == pull)
    }

    @Test func authorClaimsNeedMatchingLinesAndCompletePatches() throws {
        let session = AgentSession(workspace: Workspace(examplesOnly: true))
        for item in session.queue.items {
            let author = try #require(item.brief)
            #expect(BriefState(author, files: nil) == .checking(author))
            #expect(BriefState(author, files: []) == .mismatched)
            #expect(BriefState(author, files: session.patches[item.evidenceKey]) == .cited(author))
        }
        #expect(BriefState(nil, files: []) == .absent)
    }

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
