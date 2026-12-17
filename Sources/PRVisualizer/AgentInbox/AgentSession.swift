import Foundation
import Observation
import PRCore

@MainActor @Observable
final class AgentSession {
    let source: GitHubSource?
    let account: String
    let repositories: [String]
    let client: GitHubClient?
    let runner: HarnessClient
    let sync: InboxSync?
    let reviews: ReviewService?
    var history: [ReviewRecord] = []
    var preview: ReviewDraft?
    var mission: String?
    var failed: [String: ReviewDraft] = [:]
    @ObservationIgnored var submissions: [String: Task<Void, Never>] = [:]
    @ObservationIgnored var reconciliation: Task<Void, Never>?
    @ObservationIgnored var ledgerGeneration = 0
    let snoozes = SnoozeStore()
    var queue = TriageQueue()
    var warning: String?
    var notice: String?
    var updated: Date?
    var refreshing = false
    var retryAfter: Date?
    var retryEvidence = 0
    @ObservationIgnored private var snoozeGeneration = 0
    var detailError: String?
    var patches: [String: [ChangedFile]] = [:]
    var coverage: [String: PatchCoverage] = [:]
    var measuring: String?
    var measurementError: String?
    var analysis: [String: IndependentBrief] = [:]
    var analyzing: String?
    var analysisError: String?
    @ObservationIgnored private var analysisTask: Task<Void, Never>?
    @ObservationIgnored var refreshTask: Task<Void, Never>?

    init(workspace: Workspace, reviews: ReviewService? = nil, sync: InboxSync? = nil) {
        source = workspace.source
        account = workspace.account
        repositories = workspace.repositories
        client = workspace.source.map(workspace.client)
        self.sync = sync ?? workspace.source.map(InboxSync.init(source:))
        self.reviews = reviews ?? workspace.source.map(ReviewService.init(source:))
        runner = workspace.runner
        if source == nil { loadSamples() }
    }

    var current: InboxItem? { queue.selected }
    var files: [ChangedFile]? { current.flatMap { patches[$0.evidenceKey] } }

    func refresh() {
        guard let sync, !refreshing, retryAfter.map({ $0 <= .now }) ?? true else { return }
        refreshing = true
        refreshTask = Task {
            defer { refreshing = false }
            do {
                let result = try await sync.load(account: account, repositories: repositories)
                try Task.checkCancellation()
                do {
                    let generation = snoozeGeneration
                    let saved = try await snoozes.load(account: account, repositories: repositories, now: .now)
                    try Task.checkCancellation()
                    if snoozeGeneration == generation { queue.snoozes = saved }
                } catch {
                    try Task.checkCancellation()
                    notice = error.localizedDescription
                }
                if let reviews, history.isEmpty, !result.staleRepositories.isSuperset(of: repositories) {
                    let generation = ledgerGeneration
                    do {
                        let records = try await reviews.history(account: account, repositories: repositories)
                        try Task.checkCancellation()
                        if generation == ledgerGeneration { restore(records) }
                    } catch {
                        try Task.checkCancellation()
                        notice = error.localizedDescription
                    }
                }
                accept(result)
                if retryAfter == nil, result.staleRepositories.isEmpty { reconcile() }
            } catch {
                if !Task.isCancelled {
                    queue = TriageQueue()
                    patches = [:]
                    coverage = [:]
                    analysis = [:]
                    history = []
                    failed = [:]
                    stop()
                    warning = error.localizedDescription
                }
            }
        }
    }

    func snooze(until date: Date?) {
        guard let item = current else { return }
        let previous = queue.snoozes[item.revision]
        snoozeGeneration += 1
        queue.advance(snooze: date)
        guard source != nil else { return }
        Task {
            do { try await snoozes.set(date, for: item.pull, account: account) }
            catch {
                if queue.snoozes[item.revision] == date { queue.snoozes[item.revision] = previous }
                notice = error.localizedDescription
            }
        }
    }

    func accept(_ snapshot: InboxSnapshot) {
        retryAfter = snapshot.retryAfter
        warning = snapshot.warnings.isEmpty ? nil : snapshot.warnings.joined(separator: "\n")
        if snapshot.staleRepositories.isEmpty { updated = .now }
        let last = Dictionary(grouping: history, by: \.pullID)
        queue.returned = Set(snapshot.pulls.compactMap { pull in
            guard let record = last[pull.id]?.first(where: { $0.reviewID != nil }),
                  record.headSHA != pull.headSHA, record.verdict == .changes else { return nil }
            return pull.id
        })
        queue.replace(snapshot)
        if retryAfter == nil, detailError != nil || measurementError != nil { retryEvidence += 1 }
        let live = Set(queue.items.map(\.evidenceKey))
        patches = patches.filter { live.contains($0.key) }
        coverage = coverage.filter { live.contains($0.key) }
        analysis = analysis.filter { pair in live.contains { pair.key.hasPrefix($0 + "|") } }
    }

    func loadEvidence() async {
        if !keepsAnalysis { cancelAnalysis() }
        mission = nil
        detailError = nil
        measurementError = nil
        guard let item = current, let client, let source, !item.stale else { return }
        let key = item.evidenceKey
        do {
            if let draft = draft(.comment), let reviews {
                do {
                    let name = try await reviews.routing(for: draft)?.missionName
                    if !Task.isCancelled && current?.evidenceKey == key { mission = name }
                }
                catch { if !Task.isCancelled { notice = error.localizedDescription } }
                try Task.checkCancellation()
                guard current?.evidenceKey == key else { return }
            }
            if patches[key] == nil {
                try await Task.sleep(for: .milliseconds(85))
                let snapshot = try await client.review(for: item.pull)
                try Task.checkCancellation()
                guard current?.evidenceKey == key else { return }
                guard let live = snapshot.target, live.state != .closed,
                      item.facts == nil || live.baseSHA == item.facts?.baseSHA else {
                    detailError = "The head or base changed. Refresh before reviewing."
                    return
                }
                let priority = ReviewRisk(item.facts, files: snapshot.files)
                if patches.count >= 32, let first = patches.keys.first {
                    patches[first] = nil
                    coverage[first] = nil
                }
                patches[key] = snapshot.files
                queue.risks[key] = priority
            }
            guard coverage[key] == nil, let files = patches[key], item.ci != "Running",
                  files.count == item.facts?.fileCount else { return }
            measuring = key
            defer { if measuring == key { measuring = nil } }
            do {
                let value = try await CoverageClient.load(for: item.pull, files: files, source: source)
                try Task.checkCancellation()
                if current?.evidenceKey == key { coverage[key] = value }
            } catch {
                if !Task.isCancelled && current?.evidenceKey == key { measurementError = error.localizedDescription }
            }
        } catch {
            if !Task.isCancelled && current?.evidenceKey == key { detailError = error.localizedDescription }
        }
    }

    func analysisKey(_ item: InboxItem, _ harness: Harness) -> String {
        item.evidenceKey + "|\(harness.rawValue)|\(IndependentBrief.version)"
    }

    private var keepsAnalysis: Bool {
        guard let current, !current.stale, let analyzing else { return false }
        return analyzing.hasPrefix(current.evidenceKey + "|")
    }

    func analyze(using harness: Harness) {
        guard let item = current, !item.stale, let files, !files.isEmpty else { return }
        let key = analysisKey(item, harness)
        guard analysis[key] == nil, analyzing != key else { return }
        cancelAnalysis()
        analyzing = key
        analysisTask = Task {
            defer { if !Task.isCancelled { analyzing = nil } }
            do {
                let output = try await runner.analyze(item.pull, files: files, harness: harness)
                try Task.checkCancellation()
                guard item.evidenceKey == current?.evidenceKey else { return }
                analysis[key] = output
            } catch {
                if !Task.isCancelled { analysisError = error.localizedDescription }
            }
        }
    }

    func cancelAnalysis() {
        analysisTask?.cancel()
        analysisTask = nil
        analyzing = nil
        analysisError = nil
    }

    func stop() {
        preview = nil
        cancelAnalysis()
        refreshTask?.cancel()
        reconciliation?.cancel()
        for submission in submissions.values { submission.cancel() }
    }

    private func loadSamples() {
        var facts: [String: InboxFacts] = [:]
        var briefs: [String: AgentBrief] = [:]
        for pull in Demo.pulls {
            let files = Demo.files(for: pull)
            let totals = InboxFacts(baseSHA: "sample", checks: pull.isDraft ? "PENDING" : "SUCCESS",
                                    unresolved: 0, additions: files.reduce(0) { $0 + $1.additions },
                                    deletions: files.reduce(0) { $0 + $1.deletions }, fileCount: files.count)
            facts[pull.id] = totals
            let key = pull.id + "@" + pull.headSHA + ":sample"
            patches[key] = files
            if case .steps(let result) = Demo.visualization(for: pull, mode: .flow),
               let step = result.steps.first, let path = step.files.first,
               let line = files.first(where: { $0.path == path })?.addedLines.first {
                let evidence = pull.number == 482
                    ? [PatchReference(path: "src/editor/receive.ts", line: 6),
                       PatchReference(path: "tests/draft-sync.spec.ts", line: 7)]
                    : [PatchReference(path: path, line: line)]
                briefs[pull.id] = AgentBrief(agent: pull.number == 482 ? "Codex" : "Claude", head: pull.headSHA,
                                             change: result.summary, risk: step.detail, evidence: evidence)
            }
            queue.risks[key] = ReviewRisk(totals, files: files)
        }
        queue.replace(InboxSnapshot(pulls: Demo.pulls, facts: facts), samples: briefs)
        if let item = queue.items.first(where: { $0.pull.number == 482 }) { queue.select(item) }
    }
}
