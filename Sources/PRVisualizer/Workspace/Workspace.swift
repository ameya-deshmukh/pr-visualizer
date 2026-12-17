import Foundation
import Observation
import PRCore

/// Preferences and locally inferred maps survive a launch. PRs, patches and responses stay in memory.
@MainActor @Observable
final class Workspace {
    private(set) var source: GitHubSource?
    private(set) var account = ""
    private(set) var changedAccount = false
    private(set) var avatarURL: URL?
    private(set) var repositories: [String] = []
    private(set) var pulls: [PullRequest] = []
    private(set) var selected: PullRequest?
    private(set) var files: [ChangedFile] = []
    private(set) var mergeTarget: MergeTarget?
    private var pending: (request: Task<Void, Never>, deadline: Task<Void, Never>, phase: WritePhase)?
    var writePhase: WritePhase? { pending?.phase }
    var applying: Bool { pending != nil }
    var unconfirmedPull: PullRequest?
    var filter = "" {
        didSet { if selected == nil, let first = visiblePulls.first { select(first) } }
    }
    var actionNotice: String?
    var visiblePulls: [PullRequest] {
        guard !filter.isEmpty else { return pulls }
        return pulls.filter { pull in
            [pull.title, pull.id, pull.author, pull.head].contains { $0.localizedCaseInsensitiveContains(filter) }
        }
    }
    private(set) var repositoryMap: RepositoryMap?
    private var maps: RepositoryMaps { RepositoryMaps(defaults: defaults) }
    private(set) var buildingMap = false
    var refreshing: Bool { inboxTask != nil }
    var loadingFiles: Bool { filesTask != nil }
    var generating: Bool { generationTask != nil && !revising }
    private(set) var revising = false
    var diagramRequest = ""
    private struct DiagramCheckpoint { let generated: VisualResult? }
    private var checkpoint: DiagramCheckpoint?
    var canUndoDiagramEdit: Bool { checkpoint != nil && generationTask == nil }
    private(set) var inboxError: String?
    private(set) var filesError: String?
    private(set) var generationError: String?
    let questions = DiagramQuestions()
    let diagrams: DiagramSaving
    let tutor = TutorSession()
    var expandedPane: ReviewPane?

    var mode: VisualMode = .sketchbook {
        didSet { if oldValue != mode { stopGeneration() } }
    }
    var harness: Harness {
        didSet {
            guard oldValue != harness else { return }
            tutor.reset(keepOpen: true)
            stopGeneration()
            if !examplesOnly { defaults.set(harness.rawValue, forKey: "harness") }
        }
    }
    var isSample: Bool { source == nil }
    var generated: VisualResult? { responses[mode]?[harness] }
    var visual: VisualResult? {
        if let generated { return generated }
        guard isSample, let selected else { return nil }
        return Demo.visualization(for: selected, mode: mode)
    }

    private var responses: [VisualMode: [Harness: VisualResult]] = [:]
    private let defaults: UserDefaults
    private let examplesOnly: Bool
    let client: (GitHubSource) -> GitHubClient
    let runner: HarnessClient
    private var inboxTask: Task<Void, Never>?
    private var filesTask: Task<Void, Never>?
    private var statusTask: Task<Void, Never>?
    private var generationTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, runner: HarnessClient = HarnessClient(), examplesOnly: Bool = false,
         archive: DiagramArchive = .shared,
         client: @escaping (GitHubSource) -> GitHubClient = GitHubClient.init(source:)) {
        self.defaults = defaults
        self.diagrams = DiagramSaving(defaults, archive: archive)
        self.examplesOnly = examplesOnly
        self.runner = runner
        self.client = client
        if examplesOnly {
            harness = .codex
            return
        }
        harness = defaults.string(forKey: "harness").flatMap(Harness.init(rawValue:)) ?? .codex
        if let key = defaults.string(forKey: "connection"), let source = GitHubSource(rawValue: key),
           let name = defaults.string(forKey: "login"), !name.isEmpty {
            self.source = source
            account = name
            repositories = defaults.stringArray(forKey: "repositories") ?? []
            let oldPilot = "ameya-deshmukh/pr-visualizer"
            if repositories.contains(where: { $0.lowercased() == oldPilot }) {
                repositories.removeAll { [oldPilot, CoverageClient.pilot].contains($0.lowercased()) }
                repositories.append(CoverageClient.pilot)
                repositories.sort()
                defaults.set(repositories, forKey: "repositories")
            }
        }
    }

    // An inbox confirmation must not change the PR or discard drafts in the visualizer behind it.
    convenience init(confirmation target: MergeTarget, from parent: Workspace) {
        self.init(defaults: parent.defaults, runner: parent.runner, examplesOnly: parent.examplesOnly,
                  client: parent.client)
        account = parent.account
        repositories = parent.repositories
        source = parent.source
        selected = target.pull
        mergeTarget = target
    }

    func reflectReady(_ open: PullRequest) {
        guard !open.isDraft else { return }
        actionNotice = "#\(open.number) is ready for review."
        if let index = pulls.firstIndex(where: { open.sameContent(as: $0) }) { pulls[index] = open }
        if open.sameContent(as: selected), let source {
            selected = open
            recheckStatus(open, using: client(source))
        }
    }

    func configure(_ connection: GitHubSource?, login: String = "", repositories names: [String] = []) {
        guard !examplesOnly else { return }
        stopWaiting()
        if login != account || connection != source { avatarURL = nil }
        for repository in repositories where login != account || !names.contains(repository) {
            maps.remove(repository, account: account)
        }
        actionNotice = nil
        unconfirmedPull = nil
        source = connection
        account = login
        changedAccount = false
        repositories = names.sorted()
        defaults.set(connection?.rawValue, forKey: "connection")
        defaults.set(login, forKey: "login")
        defaults.set(repositories, forKey: "repositories")
        pulls = []
        filter = ""
        select(nil)
        refresh()
    }

    func refresh() {
        if !applying { reloadInbox() }
    }

    private func reloadInbox(updated: PullRequest? = nil) {
        inboxTask?.cancel()
        inboxError = nil
        inboxTask = nil
        guard let source else {
            pulls = Demo.pulls
            select(pulls.first)
            return
        }
        let service = client(source)
        inboxTask = Task {
            defer { if !Task.isCancelled { inboxTask = nil } }
            do {
                let profile = try await service.profile()
                try Task.checkCancellation()
                changedAccount = profile.login != account
                guard profile.login == account else {
                    unconfirmedPull = nil
                    actionNotice = nil
                    avatarURL = nil
                    pulls = []
                    select(nil)
                    inboxError = "The GitHub account changed. Disconnect and choose the new account."
                    return
                }
                avatarURL = profile.avatarURL
                guard !repositories.isEmpty else { return }
                if let updated {
                    for _ in 0..<3 {
                        if (try? await service.mergeTarget(for: updated)) == nil { break }
                        try await Task.sleep(for: .seconds(1))
                    }
                    try Task.checkCancellation()
                }
                let result = try await service.openPulls(in: repositories)
                try Task.checkCancellation()
                inboxError = result.errors.isEmpty ? nil : result.errors.joined(separator: "\n")
                if result.errors.isEmpty { unconfirmedPull = nil }
                pulls = result.pulls
                let preferred = selected?.id ?? updated?.id
                let next = pulls.first { $0.id == preferred } ?? visiblePulls.first
                if next != selected || filesError != nil { select(next) }
                else if let next, !loadingFiles { recheckStatus(next, using: service) }
            } catch {
                if !Task.isCancelled { inboxError = error.localizedDescription }
            }
        }
    }

    func canMove(by offset: Int) -> Bool {
        let list = visiblePulls
        guard !applying, let index = list.firstIndex(where: { $0.id == selected?.id }) else { return false }
        return list.indices.contains(index + offset)
    }

    func moveSelection(by offset: Int) {
        let list = visiblePulls
        guard !applying, let index = list.firstIndex(where: { $0.id == selected?.id }),
              list.indices.contains(index + offset) else { return }
        select(list[index + offset])
    }

    func openFromInbox(_ pull: PullRequest, mode: VisualMode?) -> Bool {
        guard !applying, isSample ? Demo.pulls.contains(pull) : repositories.contains(pull.repository) else { return false }
        inboxTask?.cancel()
        inboxTask = nil
        if let index = pulls.firstIndex(where: { $0.id == pull.id }) { pulls[index] = pull }
        else { pulls.insert(pull, at: 0) }
        if let mode { self.mode = mode }
        if pull != selected || filesError != nil { select(pull) }
        filter = ""
        return true
    }

    func select(_ pull: PullRequest?) {
        tutor.reset()
        stopWaiting()
        statusTask?.cancel()
        statusTask = nil
        mergeTarget = nil
        filesTask?.cancel()
        filesTask = nil
        stopGeneration()
        responses = [:]
        selected = pull
        repositoryMap = nil
        filesError = nil
        files = []
        guard let pull else { return }
        guard let source else {
            files = Demo.files(for: pull)
            repositoryMap = Demo.eagleMap(for: pull)
            return
        }
        repositoryMap = maps.read(pull.repository, account: account)
        let service = client(source)
        filesTask = Task {
            defer { if !Task.isCancelled { filesTask = nil } }
            do {
                let snapshot = try await service.review(for: pull)
                try Task.checkCancellation()
                files = snapshot.files
                mergeTarget = snapshot.target
                if snapshot.target?.state == .checking { recheckStatus(pull, using: service, delay: true) }
            } catch {
                if !Task.isCancelled { filesError = error.localizedDescription }
            }
        }
    }

    /// Fetch tree names without starting a harness. A failed rebuild leaves the last good map intact.
    func rebuildMap() {
        guard let source, let pull = selected, generationTask == nil else { return }
        questions.reset()
        generationError = nil
        generationTask = Task {
            defer { if !Task.isCancelled { generationTask = nil } }
            do {
                try await loadMap(for: pull, using: source)
            } catch {
                if !Task.isCancelled {
                    generationError = "Unable to read the repository tree. Check GitHub Contents read access and try again."
                }
            }
        }
    }

    private func loadMap(for pull: PullRequest, using source: GitHubSource) async throws {
        try Task.checkCancellation()
        buildingMap = true
        defer { if !Task.isCancelled { buildingMap = false } }
        let map = try await client(source).repositoryMap(for: pull.repository)
        try Task.checkCancellation()
        guard pull.sameContent(as: selected) else { throw CancellationError() }
        if map != repositoryMap {
            responses[.eagle] = nil
            if mode == .eagle { clearDiagramEdit() }
        }
        maps.save(map, for: pull.repository, account: account)
        repositoryMap = map
    }

    func generate() { startGeneration(edit: nil) }

    func reviseDiagram() {
        guard let visual, let edit = DiagramEdit(request: diagramRequest, current: visual) else { return }
        startGeneration(edit: edit)
    }

    func undoDiagramEdit() {
        guard canUndoDiagramEdit, let checkpoint else { return }
        responses[mode, default: [:]][harness] = checkpoint.generated
        self.checkpoint = nil
        generationError = nil
    }

    private func clearDiagramEdit() {
        checkpoint = nil
        diagramRequest = ""
    }

    private func startGeneration(edit: DiagramEdit?) {
        guard let pull = selected, !files.isEmpty, generationTask == nil else { return }
        revising = edit != nil
        if !revising { questions.reset() }
        generationError = nil
        generationTask = Task { [mode, harness, files] in
            defer {
                if !Task.isCancelled {
                    revising = false
                    generationTask = nil
                }
            }
            do {
                if mode == .eagle, repositoryMap == nil, let source {
                    do {
                        try await loadMap(for: pull, using: source)
                    } catch {
                        try Task.checkCancellation()
                        // A token with only Pull requests read access cannot read the tree.
                        // Keep this reduced map local to the current selection.
                        repositoryMap = .build(paths: files.map(\.path), origin: .changes)
                    }
                }
                let output = try await runner.generate(pull: pull, files: files, mode: mode,
                                                       harness: harness, map: repositoryMap, edit: edit)
                try Task.checkCancellation()
                guard pull.sameContent(as: selected) else { return }
                if revising && output == visual {
                    generationError = "The diagram came back unchanged. Try a more specific example."
                    return
                }
                checkpoint = revising ? DiagramCheckpoint(generated: generated) : nil
                diagramRequest = ""
                responses[mode, default: [:]][harness] = output
                diagrams.didGenerate(in: self)
            } catch {
                if !Task.isCancelled { generationError = error.localizedDescription }
            }
        }
    }

    func stopGeneration() {
        expandedPane = nil
        questions.reset()
        clearDiagramEdit()
        cancelGeneration()
    }

    func cancelGeneration() {
        generationTask?.cancel()
        generationTask = nil
        revising = false
        buildingMap = false
        generationError = nil
    }

    func stop() {
        tutor.reset()
        stopWaiting()
        inboxTask?.cancel()
        statusTask?.cancel()
        statusTask = nil
        filesTask?.cancel()
        stopGeneration()
        inboxTask = nil
        filesTask = nil
    }
}

extension Workspace {
    private func recheckStatus(_ pull: PullRequest, using service: GitHubClient, delay: Bool = false) {
        statusTask?.cancel()
        mergeTarget = nil
        statusTask = Task {
            defer { if !Task.isCancelled { statusTask = nil } }
            do {
                for attempt in 0...3 {
                    if delay || attempt > 0 { try await Task.sleep(for: .seconds(1)) }
                    let live = try await service.mergeTarget(for: pull)
                    try Task.checkCancellation()
                    guard selected == pull else { return }
                    if live.state != .checking || attempt == 3 {
                        mergeTarget = live
                        return
                    }
                }
            } catch {
                if !Task.isCancelled { mergeTarget = nil }
            }
        }
    }

    var checkingStatus: Bool { loadingFiles || statusTask != nil }

    func canAct(on target: MergeTarget) -> Bool {
        !applying && !refreshing && !checkingStatus && source != nil && !account.isEmpty &&
        target == mergeTarget && target.pull == selected && repositories.contains(target.pull.repository)
    }

    enum Change { case markReady, squash, update, publish(ConflictProposal) }
    private enum Outcome { case ready(MergeTarget), merged(String), reload(String) }
    enum ActionError: LocalizedError {
        case stale, verificationTimedOut, timedOut
        var errorDescription: String? {
            switch self {
            case .stale: "This review changed. Refresh the PR before continuing."
            case .verificationTimedOut: "The review check timed out. No change was sent to GitHub. Refresh to check the PR again."
            case .timedOut: "The request timed out. GitHub may still finish the change. Check the PR on GitHub and refresh."
            }
        }
    }

    func stopWaiting() {
        guard let pending else { return }
        pending.request.cancel()
        pending.deadline.cancel()
        self.pending = nil
        if pending.phase != .verifying { unconfirmedPull = selected }
        mergeTarget = nil
    }

    func apply(_ change: Change, to target: MergeTarget, timeout: Duration = .seconds(60),
               completion: @escaping (Result<Void, Error>) -> Void) {
        guard canAct(on: target), let source else {
            completion(.failure(ActionError.stale))
            return
        }
        let service = client(source)
        let pull = target.pull
        let login = account
        actionNotice = nil
        unconfirmedPull = nil
        // End the wait even if a transport ignores task cancellation.
        let deadline = Task {
            do { try await Task.sleep(for: timeout) } catch { return }
            guard !Task.isCancelled else { return }
            let error: ActionError = writePhase == .verifying ? .verificationTimedOut : .timedOut
            stopWaiting()
            completion(.failure(error))
        }
        let request = Task {
            do {
                try Task.checkCancellation()
                let outcome = try await perform(change, on: target, using: service, login: login)
                try Task.checkCancellation()
                guard selected == pull, self.source == source, account == login, mergeTarget == target else {
                    throw ActionError.stale
                }
                deadline.cancel()
                pending = nil
                advance(after: outcome, pull: pull, using: service)
                completion(.success(()))
            } catch {
                guard !Task.isCancelled else { return }
                deadline.cancel()
                if error is UnconfirmedWrite { unconfirmedPull = pull }
                if case .publish = change, writePhase == .submitting { unconfirmedPull = pull }
                pending = nil
                mergeTarget = nil
                completion(.failure(error))
            }
        }
        pending = (request, deadline, .verifying)
    }

    private func report(_ phase: WritePhase) throws {
        try Task.checkCancellation()
        pending?.phase = phase
    }

    private func perform(_ change: Change, on target: MergeTarget, using service: GitHubClient,
                         login: String) async throws -> Outcome {
        let pull = target.pull
        switch change {
        case .markReady:
            return .ready(try await service.markReady(target, account: login, progress: report))
        case .squash:
            let commit = try await service.squash(target, account: login, progress: report)
            return .merged("Merged #\(pull.number) into \(pull.base) · \(commit.prefix(7))")
        case .update:
            try await service.updateBranch(target, account: login, progress: report)
            return .reload("GitHub accepted the update for #\(pull.number). Checks may restart.")
        case .publish(let proposal):
            guard proposal.target == target else { throw ActionError.stale }
            let commit = try await proposal.publish(progress: report)
            return .reload("Pushed the resolution to \(pull.head) · \(commit.prefix(7)). Review the updated PR before merging.")
        }
    }

    private func advance(after outcome: Outcome, pull: PullRequest, using service: GitHubClient) {
        switch outcome {
        case .ready(let current):
            if let index = pulls.firstIndex(of: pull) { pulls[index] = current.pull }
            selected = current.pull
            mergeTarget = current
            actionNotice = "#\(pull.number) is ready for review."
            if current.state == .checking { recheckStatus(current.pull, using: service, delay: true) }
        case .merged(let message):
            actionNotice = message
            let index = visiblePulls.firstIndex(of: pull) ?? 0
            pulls.removeAll { $0.id == pull.id }
            let remaining = visiblePulls
            select(remaining.indices.contains(index) ? remaining[index] : remaining.first)
        case .reload(let message):
            actionNotice = message
            // Invalidate all evidence for the previous tip, then wait for GitHub's asynchronous update.
            select(nil)
            reloadInbox(updated: pull)
        }
    }
}
