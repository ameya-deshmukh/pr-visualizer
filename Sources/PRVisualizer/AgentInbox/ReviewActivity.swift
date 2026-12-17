import PRCore
import SwiftUI

struct ReviewActivity: View {
    let session: AgentSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studio) private var studio
    @FocusState private var searching: Bool
    @State private var query = ""
    @State private var pending: ReviewRecord?
    @State private var busy = false
    @State private var feedback: String?
    var reader = ReaderSize(name: "review activity", width: 600, height: 500)

    var body: some View {
        let rows = entries(matching: query)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Review activity").font(.system(size: 20, weight: .semibold)).fixedSize()
                if !session.account.isEmpty {
                    Text(verbatim: "@\(session.account)").foregroundStyle(.secondary).lineLimit(1)
                        .truncationMode(.middle).help(session.account)
                }
                Spacer()
                reader.controls
                if busy { ProgressView().controlSize(.small) }
                Button("Check again", systemImage: "arrow.clockwise") {
                    busy = true
                    session.notice = nil
                    session.reconcile()
                    Task {
                        await session.reconciliation?.value
                        feedback = session.notice ?? "Finished checking. Verify any remaining unconfirmed reviews on GitHub."
                        busy = false
                    }
                }
                .keyboardShortcut("r", modifiers: .command)
                .fixedSize()
                .disabled(busy || session.reviews == nil || (session.retryAfter ?? .distantPast) > .now)
                .help("Check GitHub for unconfirmed reviews and retry local feedback delivery. No reviews will be sent. (⌘R)")
            }
            .padding(18)
            HStack {
                Button { searching = true } label: { Image(systemName: "magnifyingglass") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .keyboardShortcut("f", modifiers: .command).accessibilityLabel("Find review")
                TextField("Find by repository, PR, agent or status", text: $query)
                    .textFieldStyle(.plain).focused($searching)
                if query.isEmpty {
                    InboxShortcut(key: "⌘F").foregroundStyle(.secondary)
                } else {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12).frame(height: 36)
            .studioPanel(cornerRadius: 12)
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(searching ? studio.accent : .clear))
            .padding(.horizontal, 18).padding(.bottom, 12)
            if rows.isEmpty {
                ContentUnavailableView(query.isEmpty ? "No reviews yet" : "No matching reviews",
                                       systemImage: query.isEmpty ? "text.bubble" : "magnifyingglass")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { entry in
                            row(entry).padding(.vertical, studio.rowInset)
                            if entry.id != rows.last?.id { Divider() }
                        }
                    }.padding(.horizontal, 18)
                }
                .clipShape(.rect(cornerRadius: 16)).studioPanel(cornerRadius: 16)
                .padding(.horizontal, 18)
            }
            HStack {
                Text(verbatim: feedback ?? "Checking again never resends a review.")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 18).padding(.vertical, 14)
        }
        .readerFrame(reader)
        .background(studio.canvas)
        .alert("Clear this unconfirmed review?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), presenting: pending) { record in
            Button("Cancel", role: .cancel) {}
            Button("I checked GitHub. Clear locally", role: .destructive) {
                busy = true
                Task {
                    await session.clearAfterCheckingGitHub(record)
                    feedback = session.notice
                    busy = false
                }
            }
        } message: { record in
            Text("First check \(record.repository) #\(record.number) on GitHub for your review of \(record.headSHA.prefix(8)). Only clear if it’s missing. This stops local checks and allows a new review.")
        }
    }

    private func row(_ entry: ReviewActivityEntry) -> some View {
        let caution = StudioAccent.orange.color(dark: studio.dark)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: entry.pull).font(.headline).lineLimit(1).truncationMode(.middle).help(entry.pull)
                Text(verbatim: String(entry.sha.prefix(8))).font(.callout.monospaced()).foregroundStyle(.secondary)
                    .fixedSize().help(entry.sha)
                Spacer()
                Label(entry.status, systemImage: entry.icon).font(.callout.weight(.medium))
                    .foregroundStyle(entry.confirmed ? studio.accent : caution).fixedSize()
            }
            HStack {
                Text(verbatim: entry.details).lineLimit(1).help(entry.details)
                Spacer()
                if let date = entry.record?.date { Text(date.formatted(date: .abbreviated, time: .shortened)).fixedSize() }
            }.font(.callout).foregroundStyle(.secondary)
            if let message = entry.failure {
                Text(verbatim: message).lineLimit(3).help(message).textSelection(.enabled).foregroundStyle(caution)
            }
            HStack {
                if let record = entry.record {
                    if entry.confirmed {
                        Label(record.deliveryIssue ? "Local feedback pending" : "Feedback saved locally", systemImage: "lock")
                            .foregroundStyle(record.deliveryIssue ? caution : .secondary)
                    } else {
                        Text("Check GitHub before clearing.").foregroundStyle(.secondary)
                    }
                } else if let item = session.queue.items.first(where: { $0.revision == entry.id }) {
                    Button("Show in inbox") {
                        session.queue.show(item)
                        dismiss()
                    }
                }
                Spacer()
                if let record = entry.record, !entry.confirmed {
                    Button("Clear locally…") { pending = record }.disabled(busy || session.reviews == nil)
                }
                if let link = entry.link {
                    Link("Open on GitHub", destination: link).foregroundStyle(studio.accent)
                }
            }.controlSize(.small).font(.callout)
        }
    }

    func entries(matching query: String) -> [ReviewActivityEntry] {
        let rejected = session.failed.keys.sorted().compactMap { key -> ReviewActivityEntry? in
            guard let draft = session.failed[key], case .rejected(let failure) = session.queue.marks[key] else { return nil }
            let pull = draft.pull
            return ReviewActivityEntry(id: key, pull: "\(pull.repository) #\(pull.number)", sha: pull.headSHA,
                                       agent: draft.agent, verdict: draft.verdict, reason: draft.reason,
                                       link: GitHubClient.isValidRepository(pull.repository) && pull.number > 0 ? pull.url : nil,
                                       failure: failure, record: nil)
        }
        let saved = session.history.map { record in
            ReviewActivityEntry(id: record.id.uuidString, pull: "\(record.repository) #\(record.number)", sha: record.headSHA,
                                agent: record.agent, verdict: record.verdict, reason: record.reason, link: record.link,
                                failure: nil, record: record)
        }
        let ordered = saved.filter { !$0.confirmed } + rejected + saved.filter(\.confirmed)
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? ordered : ordered.filter { entry in
            entry.status.lowercased().hasPrefix(term.lowercased()) ||
                [entry.pull, entry.details, entry.sha].contains { $0.localizedCaseInsensitiveContains(term) }
        }
    }
}

struct ReviewActivityEntry: Identifiable {
    let id, pull, sha: String
    let agent: String?
    let verdict: ReviewVerdict
    let reason: ReviewReason?
    let link: URL?
    let failure: String?
    let record: ReviewRecord?

    var confirmed: Bool { record?.reviewID != nil }
    var status: String { confirmed ? "Confirmed" : failure == nil ? "Unconfirmed" : "Rejected" }
    var icon: String { confirmed ? "checkmark.circle" : failure == nil ? "questionmark.circle" : "exclamationmark.circle" }
    var details: String {
        [agent ?? "Unattributed", verdict.rawValue, reason?.rawValue, record?.routing?.missionName]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
