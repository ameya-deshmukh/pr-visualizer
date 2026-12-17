import PRCore
import SwiftUI

struct DiagramTimeline: View {
    let scope: DiagramScope
    let workspace: Workspace
    let chat: Bool
    @AppStorage private var automatic: Bool
    @State private var entries: [DiagramSnapshot] = []
    @State private var selected: String?
    @State private var source = Source.all
    @State private var revision: String?
    @State private var busy = false
    @State private var error: String?
    @State private var saved = false
    @Environment(\.studio) private var studio

    private enum Source: Hashable { case all, review, conversation(UUID) }
    private var storage: DiagramSaving { workspace.diagrams }
    private var threads: [UUID] { unique(entries.reversed().compactMap(\.thread)) }
    private var revisions: [String] { unique(entries.map(\.revision)) }
    private var visible: [DiagramSnapshot] {
        entries.filter { entry in
            let group = entry.thread.map(Source.conversation) ?? .review
            return (source == .all || source == group) && (revision == nil || revision == entry.revision)
        }
    }
    private var current: Bool { scope == workspace.diagramScope }

    init(scope: DiagramScope, workspace: Workspace, chat: Bool) {
        self.scope = scope
        self.workspace = workspace
        self.chat = chat
        _automatic = AppStorage(wrappedValue: false, scope.preference, store: workspace.diagrams.defaults)
    }

    private func unique<T: Hashable>(_ items: [T]) -> [T] {
        var seen: Set<T> = []
        return items.filter { seen.insert($0).inserted }
    }

    private func threadName(_ thread: UUID) -> String {
        if current, thread == workspace.questions.threadID { return "Current chat" }
        return "Chat \((threads.firstIndex(of: thread) ?? 0) + 1)"
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Picker("Source", selection: $source) {
                    Text("All sources").tag(Source.all)
                    Text("PR diagrams").tag(Source.review)
                    ForEach(threads, id: \.self) { id in Text(threadName(id)).tag(Source.conversation(id)) }
                }.labelsHidden().frame(width: 155, alignment: .leading)
                Picker("Revision", selection: $revision) {
                    Text("All revisions").tag(nil as String?)
                    ForEach(revisions, id: \.self) { sha in Text(String(sha.prefix(8))).tag(Optional(sha)) }
                }.labelsHidden().frame(width: 148, alignment: .leading)
                Spacer()
                Toggle("Auto-save for this PR", isOn: $automatic).toggleStyle(.switch).controlSize(.small)
                if current {
                    Button(saved ? "Saved" : "Save snapshot") { save() }
                        .buttonStyle(PrimaryActionStyle(accent: studio.accent, foreground: studio.onAccent))
                        .disabled(busy || saved || (chat ? workspace.questions.picture == nil : workspace.generated == nil))
                }
            }
            if let message = error ?? storage.failures[scope] {
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                if !visible.isEmpty {
                    List(visible, selection: $selected) { entry in row(entry) }
                        .listStyle(.inset).scrollContentBackground(.hidden)
                        .frame(width: 231).studioPanel(cornerRadius: 13)
                        .clipShape(.rect(cornerRadius: 13))
                }
                if let entry = visible.first(where: { $0.id == selected }) {
                    SnapshotPreview(scope: scope, entry: entry, archive: storage.archive) {
                        entries.removeAll { $0.id == entry.id }
                        saved = false
                        source = .all
                        revision = nil
                        selected = entries.first?.id
                    }.id(entry.id)
                } else {
                    ContentUnavailableView {
                        Label(visible.isEmpty ? "No snapshots" : "Choose a snapshot", systemImage: "photo.on.rectangle")
                    } description: {
                        Text(entries.isEmpty ? "Save a diagram here or turn on auto-save for future PR and chat diagrams." :
                             visible.isEmpty ? "Try a different source or revision." : "Use the list to revisit a saved diagram.")
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            Text("Saved on this Mac as images only. Up to \(DiagramArchive.countLimit) snapshots or \(DiagramArchive.sizeLimitMiB) MiB per PR.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .task(id: storage.updated) { await reload() }
        .onChange(of: visible.map(\.id)) { _, ids in
            if !ids.contains(where: { $0 == selected }) { selected = ids.first }
        }
    }

    private func row(_ entry: DiagramSnapshot) -> some View {
        let style = entry.style.label
        return HStack(alignment: .top, spacing: 9) {
            Image(systemName: style.systemImage).frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 4) {
                Text(style.title).fontWeight(.semibold)
                let source = entry.thread.map { "\(threadName($0)) · \(entry.kind.rawValue.capitalized)" } ?? "PR diagram"
                Text(source).font(.callout)
                Text(entry.date.formatted(date: .abbreviated, time: .standard)).font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    Text(String(entry.revision.prefix(8))).font(.system(.caption, design: .monospaced)).help(entry.revision)
                    if current && workspace.selected?.headSHA == entry.revision {
                        Text("Current revision").font(.caption)
                    }
                }.foregroundStyle(.secondary)
            }
        }.padding(.vertical, 7)
    }

    private func reload(preferred: String? = nil) async {
        do {
            let snapshots = try await storage.archive.list(scope)
            try Task.checkCancellation()
            let initial = entries.isEmpty && preferred == nil
            entries = snapshots
            if initial, chat, current, let id = workspace.questions.threadID, threads.contains(id) {
                source = .conversation(id)
            }
            selected = preferred ?? visible.first(where: { $0.id == selected })?.id ?? visible.first?.id
            error = nil
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func save() {
        guard current, !busy, let capture = DiagramCapture(workspace, chat: chat) else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let id = try await capture.save(to: storage.archive)
                storage.failures[scope] = nil
                source = .all
                revision = nil
                await reload(preferred: id)
                saved = true
            } catch { self.error = error.localizedDescription }
        }
    }
}
