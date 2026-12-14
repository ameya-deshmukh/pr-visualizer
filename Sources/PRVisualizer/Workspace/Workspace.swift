import Foundation
import Observation
import PRCore

/// Only connection preferences survive a launch. PRs, patches and responses stay in memory.
@MainActor @Observable
final class Workspace {
    private(set) var source: GitHubSource?
    private(set) var account = ""
    private(set) var repositories: [String] = []
    private(set) var pulls: [PullRequest] = []
    private(set) var selected: PullRequest?
    private(set) var files: [ChangedFile] = []
    private(set) var refreshing = false
    private(set) var loadingFiles = false
    private(set) var generating = false
    private(set) var inboxError: String?
    private(set) var filesError: String?
    private(set) var generationError: String?

    var mode: VisualMode = .flow {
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
    var generated: Visualization? { responses[mode]?[harness] }
    var visual: Visualization? {
        if let generated { return generated }
        guard isSample, let selected else { return nil }
        return Demo.visualization(for: selected, mode: mode)
    }

    private var responses: [VisualMode: [Harness: Visualization]] = [:]
    private let defaults: UserDefaults
    private let client: (GitHubSource) -> GitHubClient
    let runner: HarnessClient
    @ObservationIgnored private var inboxTask: Task<Void, Never>?
    @ObservationIgnored private var filesTask: Task<Void, Never>?
    @ObservationIgnored private var generationTask: Task<Void, Never>?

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
        refreshing = false
        guard let source else {
            pulls = Demo.pulls
            select(pulls.first)
            return
        }
        guard !repositories.isEmpty else { return }
        let service = client(source)
        refreshing = true
        let previous = selected
        inboxTask = Task {
            defer { if !Task.isCancelled { refreshing = false } }
            do {
                let login = try await service.login()
                try Task.checkCancellation()
                guard login == account else {
                    pulls = []
                    select(nil)
                    inboxError = "The GitHub account changed. Disconnect and choose the new account."
                    return
                }
            } catch {
                if !Task.isCancelled { inboxError = error.localizedDescription }
                return
            }
            var updated: [PullRequest] = []
            var errors: [String] = []
            for repo in repositories {
                if Task.isCancelled { return }
                do { updated += try await service.openPulls(in: repo) }
                catch { errors.append("\(repo) · \(error.localizedDescription)") }
            }
            guard !Task.isCancelled else { return }
            inboxError = errors.isEmpty ? nil : errors.joined(separator: "\n")
            pulls = updated.sorted { $0.updatedAt > $1.updatedAt }
            let next = pulls.first { $0.id == selected?.id } ?? pulls.first
            if next != selected || filesError != nil || previous == nil { select(next) }
        }
    }

    func select(_ pull: PullRequest?) {
        filesTask?.cancel()
        stopGeneration()
        responses = [:]
        selected = pull
        filesError = nil
        files = []
        loadingFiles = false
        guard let pull else { return }
        guard let source else {
            files = Demo.files(for: pull)
            return
        }
        let service = client(source)
        loadingFiles = true
        filesTask = Task {
            defer { if !Task.isCancelled { loadingFiles = false } }
            do {
                let snapshot = try await service.files(for: pull)
                try Task.checkCancellation()
                files = snapshot
            } catch {
                if !Task.isCancelled { filesError = error.localizedDescription }
            }
        }
    }

    /// Only called by the Visualize action. Changing a selection never triggers a paid call.
    func generate() {
        guard let pull = selected, !files.isEmpty, !generating else { return }
        generationError = nil
        generating = true
        generationTask = Task { [mode, harness, files] in
            defer { if !Task.isCancelled { generating = false } }
            do {
                let output = try await runner.generate(pull: pull, files: files, mode: mode, harness: harness)
                try Task.checkCancellation()
                responses[mode, default: [:]][harness] = output
            } catch {
                if !Task.isCancelled { generationError = error.localizedDescription }
            }
        }
    }

    func stopGeneration() {
        generationTask?.cancel()
        generating = false
        generationError = nil
    }

    func stop() {
        inboxTask?.cancel()
        filesTask?.cancel()
        stopGeneration()
        refreshing = false
        loadingFiles = false
    }
}
