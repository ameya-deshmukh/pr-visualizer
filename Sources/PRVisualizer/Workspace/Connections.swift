import PRCore
import SwiftUI

struct Connections: View {
    let state: Workspace
    @Environment(\.studio) private var studio
    @Environment(\.dismiss) private var dismiss
    @State private var method = GitHubSource.cli
    @State private var token = ""
    @State private var working = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(systemName: state.isSample ? "link" : "folder.badge.gearshape")
                    .font(.title2.weight(.medium)).foregroundStyle(studio.accent)
                    .frame(width: 40, height: 40)
                    .studioGlass(cornerRadius: 13)
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.isSample ? "Connect GitHub" : "Choose repositories")
                        .font(.title2.bold())
                    Text(state.isSample ? "Read pull requests without checking out code."
                         : "@\(state.account)  ·  \(state.source == .cli ? "GitHub CLI" : "Fine-grained token")")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !state.isSample { Button("Disconnect") { disconnect() } }
            }
            if let error { Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.orange) }
            if let source = state.source {
                RepositoryPicker(state: state, source: source)
            } else {
                signIn
            }
        }
        .disabled(working)
        .padding(24).frame(width: 500).background(studio.canvas)
        .interactiveDismissDisabled(working)
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Sign in with", selection: $method) {
                Text("GitHub CLI").tag(GitHubSource.cli)
                Text("Fine-grained token").tag(GitHubSource.token)
            }
            .pickerStyle(.segmented).labelsHidden()
            .onChange(of: method) { token = ""; error = nil }
            if method == .cli {
                Text("Use your existing gh login").font(.headline)
                Text("Browsing is read-only. Each draft change, review, merge, branch update or resolution push needs your confirmation and uses your CLI permissions. Choose a token to limit access by repository.")
                Text("If needed, run gh auth login in Terminal first.")
                    .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
            } else {
                Link("Create a token on GitHub ↗", destination: URL(string:
                    "https://github.com/settings/personal-access-tokens/new?name=superagent&pull_requests=read")!)
                Text("Choose repositories and set Pull requests to Read-only for browsing. Contents read enables full maps. Actions read enables coverage. Marking drafts ready, reviewing and updating branches need Pull requests write. Merging and pushing resolutions need Contents write.")
                SecureField("github_pat_…", text: $token)
                    .textFieldStyle(.roundedBorder)
                Label("Saved in your Mac’s Keychain until you disconnect.", systemImage: "lock")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                if working { ProgressView().controlSize(.small) }
                Button(method == .cli ? "Continue with gh" : "Verify and save") { connect() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(method == .token && token.isEmpty)
            }
        }
        .lineSpacing(2)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func connect() {
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                let login = switch method {
                case .cli: try await state.client(.cli).login()
                case .token: try await GitHubClient.connect(token: token)
                }
                token = ""
                state.configure(method, login: login)
            } catch { self.error = error.localizedDescription }
        }
    }

    private func disconnect() {
        working = true
        Task {
            defer { working = false }
            do {
                if state.source == .token {
                    try await GitHubClient.deleteToken()
                }
                error = nil
                state.configure(nil)
            } catch { self.error = error.localizedDescription }
        }
    }
}

private struct RepositoryPicker: View {
    let state: Workspace
    let source: GitHubSource
    @Environment(\.studio) private var studio
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var names: [String] = []
    @State private var search = ""
    @State private var nextPage: Int? = 1
    @State private var fetching = false
    @State private var error: String?

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = query.lowercased()
        let visible = query.isEmpty ? names : names.filter { $0.localizedCaseInsensitiveContains(query) }
        VStack(alignment: .leading, spacing: 12) {
            Text("Only the repositories you select here will load pull requests.").foregroundStyle(.secondary)
            HStack {
                TextField("Search or enter owner/repository", text: $search)
                    .textFieldStyle(.roundedBorder)
                if GitHubClient.isValidRepository(query),
                   !names.contains(where: { $0.lowercased() == normalized }) {
                    Button("Add") {
                        names.insert(query, at: 0)
                        chosen.insert(query)
                        search = ""
                    }
                }
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(visible, id: \.self) { name in
                        Toggle(isOn: Binding(get: { chosen.contains(name) }, set: { enabled in
                            if enabled { chosen.insert(name) } else { chosen.remove(name) }
                        })) {
                            Text(name).lineLimit(1).truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .padding(.vertical, 7).padding(.horizontal, 10)
                        .background(chosen.contains(name) ? studio.accent.opacity(0.09) : .clear)
                        Divider().opacity(0.45)
                    }
                    if visible.isEmpty && !fetching {
                        Text("No matches. Enter a full repository name to add it.")
                            .foregroundStyle(.secondary).padding(10)
                    }
                    if fetching {
                        ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding()
                    } else if nextPage != nil {
                        Button(error == nil ? "Load more repositories" : "Retry") { Task { await load() } }
                            .buttonStyle(.link).padding(10)
                    }
                }
            }
            .frame(height: 232)
            .background(.background, in: RoundedRectangle(cornerRadius: 8))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            if let error { Text(error).font(.callout).foregroundStyle(.secondary) }
            HStack {
                Text("\(chosen.count) selected").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Apply") {
                    state.configure(source, login: state.account, repositories: Array(chosen))
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .task {
            chosen = Set(state.repositories)
            names = state.repositories
            await load()
        }
    }

    private func load() async {
        guard !fetching, let page = nextPage else { return }
        fetching = true
        defer { fetching = false }
        do {
            let client = state.client(source)
            if page == 1, try await client.login() != state.account {
                error = "The GitHub account changed. Disconnect and reconnect to continue."
                return
            }
            let list = try await client.repositories(page: page)
            var known = Set(names.map { $0.lowercased() })
            names += list.names.filter { known.insert($0.lowercased()).inserted }
            nextPage = list.nextPage
            error = nil
        } catch { self.error = error.localizedDescription }
    }
}
