import Foundation
import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

private actor QueueFixture {
    private(set) var writes: [String] = []
    private var changed = false
    enum Pause { case verify, submit, confirm }
    private var pause: Pause?
    private var gate: CheckedContinuation<Void, Never>?
    var waiting: Bool { gate != nil }

    func hold(_ step: Pause) { pause = step }
    func release() {
        gate?.resume()
        gate = nil
    }

    // Simulate a transport that can finish even after local cancellation.
    private func pauseIfNeeded(_ step: Pause) async {
        guard pause == step else { return }
        pause = nil
        await withCheckedContinuation { gate = $0 }
    }

    let reject: Bool
    private var draft: Bool
    init(reject: Bool, draft: Bool = false) {
        self.reject = reject
        self.draft = draft
    }

    func markReady() async -> InboxResponse {
        writes.append("graphql")
        await pauseIfNeeded(.submit)
        guard !reject else { return InboxResponse(status: 403) }
        draft = false
        let reply = #"{"data":{"markPullRequestReadyForReview":{"pullRequest":{"id":"PR_1"}}}}"#
        return InboxResponse(status: 200, data: Data(reply.utf8))
    }

    func get(_ path: String) async throws -> Data {
        await pauseIfNeeded(writes.isEmpty ? .verify : .confirm)
        if path == "user" { return Data(#"{"login":"me"}"#.utf8) }
        if path.contains("/files?") { return Data("[]".utf8) }
        func row(_ number: Int) -> String {
            let sha = String(repeating: changed && number == 3 ? "e" : "\(number)", count: 40)
            let status = number == 3 && !changed ? "behind" : "clean"
            return """
            {"number":\(number),"title":"\(number == 2 ? "Other" : "Task")","user":{"login":"dev"},
             "state":"open","node_id":"PR_\(number)","draft":\(draft && number == 1),
             "mergeable":true,"mergeable_state":"\(status)",
             "base":{"ref":"main","sha":"\(String(repeating: "a", count: 40))","repo":{"full_name":"org/app"}},
             "head":{"ref":"pr\(number)","sha":"\(sha)","repo":{"full_name":"org/app"}},
             "updated_at":"2026-01-0\(5 - number)T00:00:00Z"}
            """
        }
        if path.contains("/pulls?") { return Data("[\(row(1)),\(row(2)),\(row(3))]".utf8) }
        guard let id = Int(path.suffix(1)) else { throw GitHubFailure("Unexpected request") }
        return Data(row(id).utf8)
    }

    func put(_ endpoint: String) async throws -> Data {
        writes.append(endpoint)
        if reject { throw GitHubFailure("Denied") }
        if pause == .confirm { throw URLError(.networkConnectionLost) }
        try await Task.sleep(for: .milliseconds(25))
        await pauseIfNeeded(.submit)
        if endpoint.hasSuffix("update-branch") { changed = true }
        return Data(#"{"merged":true,"sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}"#.utf8)
    }
}

@MainActor
struct QueueTests {
    private func connected(_ api: QueueFixture) async throws -> Workspace {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = Workspace(defaults: defaults) { _ in
            GitHubClient(get: { try await api.get($0) }, put: { path, _ in try await api.put(path) },
                         graphql: { _ in await api.markReady() })
        }
        state.configure(.cli, login: "me", repositories: ["org/app"])
        try await wait(state)
        return state
    }

    private func wait(_ state: Workspace) async throws {
        for _ in 0..<500 where state.applying || state.refreshing || state.checkingStatus {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(!state.applying && !state.refreshing && !state.checkingStatus)
    }

    private func waitForStall(_ api: QueueFixture) async throws {
        for _ in 0..<200 {
            if await api.waiting { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(await api.waiting)
    }

    private func size(of view: some View) -> CGSize {
        var result = CGSize.zero
        ImageRenderer(content: view).render { size, _ in result = size }
        return result
    }

    @Test func pagerReservesSpaceForTheLargestIndex() {
        for count in [22, 100] {
            let sizes = [0, 8, 9, count - 1].map { index in
                size(of: ReviewPager(index: index, count: count, item: .pullRequest) { _ in })
            }
            #expect(sizes.allSatisfy { $0 == sizes[0] && $0.height >= 28 })
            #expect(sizes[0].width >= size(of: PageCount(index: 0, count: count)).width + 56)
        }
    }

    @Test func toolbarProtectsBothEdgesAndStaysStillDuringStatusChecks() async throws {
        let state = try await connected(QueueFixture(reject: false))
        let controls = QueueControls(state: state, request: .constant(nil))
        let action = size(of: PullActionButton(state: state, request: .constant(nil)))
        let pager = size(of: QueueNavigation(state: state))
        let queue = size(of: controls)
        #expect(queue.height == action.height && queue.height == pager.height)
        #expect(queue.width >= pager.width + action.width + 12)

        state.moveSelection(by: 2)
        #expect(state.checkingStatus)
        #expect(size(of: controls) == queue)
        try await wait(state)
        #expect(state.mergeTarget?.state == .behind)
        #expect(size(of: controls) == queue)

        state.filter = "Other"
        state.select(state.visiblePulls.first)
        try await wait(state)
        #expect(size(of: controls).width == action.width + 8)
    }

    @Test func inboxDraftConfirmationPreservesTheOtherOpenPRAndFollowsTheRow() async throws {
        let api = QueueFixture(reject: false, draft: true)
        let state = try await connected(api)
        let session = AgentSession(workspace: state)
        let draft = try #require(state.selected)
        let base = try #require(state.mergeTarget?.baseSHA)
        let facts = InboxFacts(baseSHA: base, checks: "SUCCESS")
        session.queue.replace(InboxSnapshot(pulls: [draft], facts: [draft.id: facts]))
        session.queue.choose(.waiting)
        session.queue.query = "Task"
        let item = try #require(session.current)
        state.select(state.pulls[1])
        try await wait(state)
        state.tutor.show(selection: nil)
        state.tutor.draft = "Do not discard"
        let target = try await session.prepare(item, in: state)
        let sheet = Workspace(confirmation: target, from: state)
        #expect(await api.writes.isEmpty)
        sheet.apply(.markReady, to: target) { result in
            if case .failure = result { Issue.record("Draft action failed") }
        }
        try await wait(sheet)
        let open = try #require(sheet.selected)
        state.reflectReady(open)
        session.queue.reflectReady(open)
        #expect(session.current?.pull == open && !open.isDraft)
        #expect(session.queue.split == .review && session.queue.query == "Task")
        #expect(state.selected?.number == 2 && state.pulls.first == open)
        #expect(state.tutor.draft == "Do not discard")
        #expect(!session.canPrepare(item, in: state))
        #expect(await api.writes == ["graphql"])
    }

    @Test func offlineOrChangedInboxRowCannotBecomeReady() async throws {
        let api = QueueFixture(reject: false, draft: true)
        let state = try await connected(api)
        let session = AgentSession(workspace: state)
        let draft = try #require(state.selected)
        let mismatched = InboxFacts(baseSHA: String(repeating: "f", count: 40))
        session.queue.replace(InboxSnapshot(pulls: [draft], facts: [draft.id: mismatched]))
        session.queue.choose(.waiting)
        let item = try #require(session.current)
        await #expect(throws: Workspace.ActionError.stale) { try await session.prepare(item, in: state) }
        session.queue.replace(InboxSnapshot(pulls: [draft], facts: [draft.id: mismatched],
                                            staleRepositories: [draft.repository]))
        #expect(!session.canPrepare(item, in: state))
        #expect(await api.writes.isEmpty)
    }

    @Test(arguments: [true, false])
    func draftActionPreservesReviewAndRequiresFreshConfirmation(reject: Bool) async throws {
        let api = QueueFixture(reject: reject, draft: true)
        let state = try await connected(api)
        state.filter = "Task"
        state.tutor.show(selection: nil)
        state.tutor.draft = "In progress"
        state.questions.select(DiagramSelection(text: "Sync", context: "Editor", files: []))
        state.questions.question = "Which tab?"
        let target = try #require(state.mergeTarget)
        #expect(target.canMarkReady && !target.canSquash)
        #expect(await api.writes.isEmpty)
        await api.hold(.submit)
        var result: Result<Void, Error>?
        state.apply(.markReady, to: target) { result = $0 }
        try await waitForStall(api)
        #expect(state.writePhase == .submitting && state.selected?.isDraft == true)
        state.apply(.markReady, to: target) { duplicate in
            #expect(throws: Workspace.ActionError.self) { try duplicate.get() }
        }
        await api.release()
        try await wait(state)
        #expect(await api.writes == ["graphql"])
        #expect(state.selected == state.pulls.first && state.selected?.isDraft == reject)
        #expect(state.filter == "Task" && state.visiblePulls.map(\.number) == [1, 3])
        #expect(state.tutor.presented && state.tutor.draft == "In progress")
        #expect(state.questions.question == "Which tab?")
        #expect(!state.canAct(on: target))
        if reject {
            #expect(throws: GitHubFailure.self) { try result?.get() }
            #expect(state.actionNotice == nil && state.mergeTarget == nil)
        } else {
            try #require(result).get()
            #expect(state.mergeTarget?.canSquash == true && state.actionNotice?.contains("#1") == true)
        }
    }

    @Test func mergeAdvancesWithinFilterAndIgnoresDoubleSubmit() async throws {
        let api = QueueFixture(reject: false)
        let state = try await connected(api)
        state.filter = "Task"
        let first = try #require(state.mergeTarget)
        state.moveSelection(by: 1)
        #expect(state.selected?.number == 3)
        #expect(!state.canAct(on: first))
        state.moveSelection(by: -1)
        try await wait(state)
        #expect(await api.writes.isEmpty)
        var merge: Result<Void, Error>?
        state.apply(.squash, to: first) { merge = $0 }
        #expect(state.applying)
        state.apply(.squash, to: first) { result in
            #expect(throws: Workspace.ActionError.self) { try result.get() }
        }
        try await wait(state)
        try #require(merge).get()
        #expect(await api.writes == ["repos/org/app/pulls/1/merge"])
        #expect(state.selected?.number == 3 && state.pulls.map(\.number) == [2, 3])
        #expect(!state.canMove(by: -1) && !state.canMove(by: 1))
        #expect(state.actionNotice?.contains("#1") == true)
        #expect(!state.generating && state.visual == nil)
    }

    @Test func failedMergeKeepsReviewAndDisconnectInvalidatesIt() async throws {
        let api = QueueFixture(reject: true)
        let state = try await connected(api)
        let first = try #require(state.mergeTarget)
        var failed: Result<Void, Error>?
        state.apply(.squash, to: first) { failed = $0 }
        try await wait(state)
        #expect(throws: GitHubFailure.self) { try failed?.get() }
        #expect(state.selected == first.pull && state.actionNotice == nil && state.pulls.count == 3)
        #expect(state.mergeTarget == nil && !state.canAct(on: first))
        state.configure(nil)
        state.apply(.squash, to: first) { result in
            #expect(throws: Workspace.ActionError.self) { try result.get() }
        }
        #expect(await api.writes.count == 1)
    }

    @Test func branchUpdateRefreshesSameReviewWithoutMerging() async throws {
        let api = QueueFixture(reject: false)
        let state = try await connected(api)
        state.select(state.pulls.last)
        try await wait(state)
        let target = try #require(state.mergeTarget)
        state.apply(.update, to: target) { result in
            if case .failure = result { Issue.record("Update failed") }
        }
        try await wait(state)
        #expect(state.selected?.number == 3 && state.selected?.headSHA != target.pull.headSHA)
        #expect(state.mergeTarget?.state == .ready)
        #expect(await api.writes == ["repos/org/app/pulls/3/update-branch"])
    }

    @Test(arguments: [false, true])
    func stoppingDuringVerificationDoesNotSendTheWrite(expire: Bool) async throws {
        let api = QueueFixture(reject: false)
        let state = try await connected(api)
        let target = try #require(state.mergeTarget)
        await api.hold(.verify)
        var outcome: Result<Void, Error>?
        state.apply(.squash, to: target, timeout: expire ? .seconds(1) : .seconds(60)) { outcome = $0 }
        try await waitForStall(api)
        #expect(state.writePhase == .verifying)
        if expire {
            try await wait(state)
            #expect(throws: Workspace.ActionError.verificationTimedOut) { try outcome?.get() }
        } else {
            state.stopWaiting()
        }
        #expect(!state.applying && state.unconfirmedPull == nil && state.selected == target.pull)
        await api.release()
        state.refresh()
        try await wait(state)
        #expect(await api.writes.isEmpty)
        if !expire { #expect(outcome == nil) }
        #expect(state.unconfirmedPull == nil && state.canAct(on: target))
    }

    @Test func missingReplyShowsReadOnlyCheckThenKeepsUnconfirmedPR() async throws {
        let api = QueueFixture(reject: false)
        let state = try await connected(api)
        let target = try #require(state.mergeTarget)
        await api.hold(.confirm)
        var outcome: Result<Void, Error>?
        state.apply(.squash, to: target) { outcome = $0 }
        try await waitForStall(api)
        #expect(state.writePhase == .confirming && !state.canAct(on: target))
        await api.release()
        try await wait(state)
        #expect(throws: UnconfirmedWrite.self) { try outcome?.get() }
        #expect(state.unconfirmedPull == target.pull && state.actionNotice == nil && state.mergeTarget == nil)
        #expect(await api.writes == ["repos/org/app/pulls/1/merge"])
    }

    @Test func timeoutReleasesTheSheetBeforeALateSuccessAndRequiresRefresh() async throws {
        let api = QueueFixture(reject: false)
        let state = try await connected(api)
        let target = try #require(state.mergeTarget)
        await api.hold(.submit)
        var outcomes: [Result<Void, Error>] = []
        state.apply(.squash, to: target, timeout: .seconds(1)) { outcomes.append($0) }
        try await waitForStall(api)
        #expect(state.writePhase == .submitting)
        try await wait(state)
        #expect(state.unconfirmedPull == target.pull && state.selected == target.pull)
        #expect(state.mergeTarget == nil && !state.canAct(on: target))
        #expect(throws: Workspace.ActionError.timedOut) { try outcomes.first?.get() }
        #expect(state.canMove(by: 1))
        state.moveSelection(by: 1)
        try await wait(state)
        let next = try #require(state.mergeTarget)
        state.apply(.squash, to: next) { outcomes.append($0) }
        await api.release()
        try await wait(state)
        #expect(outcomes.count == 2)
        try #require(outcomes.last).get()
        #expect(state.pulls.map(\.number) == [1, 3] && state.selected?.number == 3)
        #expect(state.actionNotice?.contains("#2") == true)
        #expect(await api.writes == ["repos/org/app/pulls/1/merge", "repos/org/app/pulls/2/merge"])
    }

    @Test func disconnectDiscardsALateBranchUpdate() async throws {
        let api = QueueFixture(reject: false)
        let state = try await connected(api)
        state.select(state.pulls.last)
        try await wait(state)
        let target = try #require(state.mergeTarget)
        await api.hold(.submit)
        state.apply(.update, to: target) { _ in Issue.record("Obsolete callback") }
        try await waitForStall(api)
        #expect(state.writePhase == .submitting)
        state.configure(nil)
        await api.release()
        try await wait(state)
        #expect(state.isSample && state.unconfirmedPull == nil && state.actionNotice == nil)
        #expect(state.selected == Demo.pulls.first)
        #expect(await api.writes == ["repos/org/app/pulls/3/update-branch"])
    }
}
