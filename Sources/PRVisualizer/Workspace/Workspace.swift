import Foundation
import Observation
import PRCore

/// Preferences and locally inferred maps survive a launch. PRs, patches and responses stay in memory.
@MainActor @Observable
final class Workspace {
    private(set) var source: GitHubSource?
    private(set) var account = ""
    private(set) var avatarURL: URL?
    private(set) var repositories: [String] = []
    private(set) var pulls: [PullRequest] = []
    private(set) var selected: PullRequest?
    private(set) var files: [ChangedFile] = []
    private(set) var repositoryMap: RepositoryMap?
    private var maps: RepositoryMaps { RepositoryMaps(defaults: defaults) }
    private(set) var buildingMap = false
    var refreshing: Bool { inboxTask != nil }
    var loadingFiles: Bool { filesTask != nil }
    var generating: Bool { generationTask != nil }
    private(set) var inboxError: String?
    private(set) var filesError: String?
    private(set) var generationError: String?
    let questions = DiagramQuestions()

    var mode: VisualMode = .sketchbook {
        didSet { if oldValue != mode { stopGeneration() } }
    }
    var harness: Harness {
        didSet {
            guard oldValue != harness else { return }
            stopGeneration()
            defaults.set(harness.rawValue, forKey: "harness")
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
    let client: (GitHubSource) -> GitHubClient
    let runner: HarnessClient
    private var inboxTask: Task<Void, Never>?
    private var filesTask: Task<Void, Never>?
    private var generationTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, runner: HarnessClient = HarnessClient(),
         client: @escaping (GitHubSource) -> GitHubClient = GitHubClient.init(source:)) {
        self.defaults = defaults
        self.runner = runner
        self.client = client
        harness = defaults.string(forKey: "harness").flatMap(Harness.init(rawValue:)) ?? .codex
        if let key = defaults.string(forKey: "connection"), let source = GitHubSource(rawValue: key),
           let name = defaults.string(forKey: "login"), !name.isEmpty {
            self.source = source
            account = name
            repositories = defaults.stringArray(forKey: "repositories") ?? []
        }
    }

    func configure(_ connection: GitHubSource?, login: String = "", repositories names: [String] = []) {
        if login != account || connection != source { avatarURL = nil }
        for repository in repositories where login != account || !names.contains(repository) {
            maps.remove(repository, account: account)
        }
        source = connection
        account = login
        repositories = names.sorted()
        defaults.set(connection?.rawValue, forKey: "connection")
        defaults.set(login, forKey: "login")
        defaults.set(repositories, forKey: "repositories")
        pulls = []
        select(nil)
        refresh()
    }

    func refresh() {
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
                guard profile.login == account else {
                    avatarURL = nil
                    pulls = []
                    select(nil)
                    inboxError = "The GitHub account changed. Disconnect and choose the new account."
                    return
                }
                avatarURL = profile.avatarURL
                guard !repositories.isEmpty else { return }
                let result = try await service.openPulls(in: repositories)
                try Task.checkCancellation()
                inboxError = result.errors.isEmpty ? nil : result.errors.joined(separator: "\n")
                pulls = result.pulls
                let next = pulls.first { $0.id == selected?.id } ?? pulls.first
                if next != selected || filesError != nil { select(next) }
            } catch {
                if !Task.isCancelled { inboxError = error.localizedDescription }
            }
        }
    }

    func moveSelection(by offset: Int) {
        guard let index = pulls.firstIndex(where: { $0.id == selected?.id }),
              pulls.indices.contains(index + offset) else { return }
        select(pulls[index + offset])
    }

    func select(_ pull: PullRequest?) {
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
                let snapshot = try await service.files(for: pull)
                try Task.checkCancellation()
                files = snapshot
            } catch {
                if !Task.isCancelled { filesError = error.localizedDescription }
            }
        }
    }

    /// Fetch tree names without starting a harness. A failed rebuild leaves the last good map intact.
    func rebuildMap() {
        guard let source, let pull = selected, !generating else { return }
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
        guard pull == selected else { throw CancellationError() }
        if map != repositoryMap { responses[.eagle] = nil }
        maps.save(map, for: pull.repository, account: account)
        repositoryMap = map
    }

    /// Only called by the Visualize action. Changing a selection never triggers a paid call.
    func generate() {
        guard let pull = selected, !files.isEmpty, !generating else { return }
        questions.reset()
        generationError = nil
        generationTask = Task { [mode, harness, files] in
            defer { if !Task.isCancelled { generationTask = nil } }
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
                                                       harness: harness, map: repositoryMap)
                try Task.checkCancellation()
                guard pull == selected else { return }
                responses[mode, default: [:]][harness] = output
            } catch {
                if !Task.isCancelled { generationError = error.localizedDescription }
            }
        }
    }

    func stopGeneration() {
        questions.reset()
        generationTask?.cancel()
        generationTask = nil
        buildingMap = false
        generationError = nil
    }

    func stop() {
        inboxTask?.cancel()
        filesTask?.cancel()
        stopGeneration()
        inboxTask = nil
        filesTask = nil
    }
}
