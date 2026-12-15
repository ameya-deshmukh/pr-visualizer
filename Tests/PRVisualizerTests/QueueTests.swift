import Foundation
import SwiftUI
import Testing
@testable import PRCore
@testable import PRVisualizer

private actor QueueFixture {
    private(set) var writes: [String] = []
    private var changed = false
    let reject: Bool
    init(reject: Bool) { self.reject = reject }

    func get(_ path: String) throws -> Data {
        if path == "user" { return Data(#"{"login":"me"}"#.utf8) }
        if path.contains("/files?") { return Data("[]".utf8) }
        func row(_ number: Int) -> String {
            let sha = String(repeating: changed && number == 3 ? "e" : "\(number)", count: 40)
            let status = number == 3 && !changed ? "behind" : "clean"
            return """
            {"number":\(number),"title":"\(number == 2 ? "Other" : "Task")","user":{"login":"dev"},
             "state":"open","draft":false,"mergeable":true,"mergeable_state":"\(status)",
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
        try await Task.sleep(for: .milliseconds(25))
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
            GitHubClient(get: { try await api.get($0) }, put: { path, _ in try await api.put(path) })
        }
        state.configure(.cli, login: "me", repositories: ["org/app"])
        try await wait(state)
        return state
    }

    private func wait(_ state: Workspace) async throws {
        for _ in 0..<500 where state.refreshing || state.checkingStatus {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(!state.refreshing && !state.checkingStatus)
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
        let merge = Task { try await state.apply(.squash, to: first) }
        while !state.applying && state.selected?.number == 1 { await Task.yield() }
        await #expect(throws: Workspace.ActionError.self) { try await state.apply(.squash, to: first) }
        try await merge.value
        try await wait(state)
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
        await #expect(throws: GitHubFailure.self) { try await state.apply(.squash, to: first) }
        #expect(state.selected == first.pull && state.actionNotice == nil && state.pulls.count == 3)
        state.configure(nil)
        await #expect(throws: Workspace.ActionError.self) { try await state.apply(.squash, to: first) }
        #expect(await api.writes.count == 1)
    }

    @Test func branchUpdateRefreshesSameReviewWithoutMerging() async throws {
        let api = QueueFixture(reject: false)
        let state = try await connected(api)
        state.select(state.pulls.last)
        try await wait(state)
        let target = try #require(state.mergeTarget)
        try await state.apply(.update, to: target)
        try await wait(state)
        #expect(state.selected?.number == 3 && state.selected?.headSHA != target.pull.headSHA)
        #expect(state.mergeTarget?.state == .ready)
        #expect(await api.writes == ["repos/org/app/pulls/3/update-branch"])
    }
}
