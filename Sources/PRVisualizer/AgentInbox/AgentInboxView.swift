import PRCore
import SwiftUI

struct AgentInboxView: View {
    let session: AgentSession
    let workspace: Workspace
    let back: () -> Void
    let open: (PullRequest, VisualMode?) -> Void
    @FocusState private var searching: Bool
    @State private var panel: Panel?
    @State private var focusEvidence = 0
    @State private var expanded = false
    @AppStorage("sidebarOnRight") private var onRight = false
    var panes = PanePreferences()
    @Environment(\.scenePhase) private var phase
    @Environment(\.studio) private var studio

    private enum Panel: Identifiable {
        case commands, activity, snooze(InboxItem), styles(InboxItem), ready(InboxItem)
        case patch([ChangedFile], ChangedFile, PatchReference?)

        var id: String {
            switch self {
            case .commands: "commands"
            case .activity: "activity"
            case .snooze: "snooze"
            case .styles: "styles"
            case .ready: "ready"
            case .patch: "patch"
            }
        }
    }

    private var current: InboxItem? { session.current }
    private var evidenceID: String {
        guard let current else { return "" }
        return current.evidenceKey + current.ci + String(current.stale) + String(session.retryEvidence)
    }

    var body: some View {
        GeometryReader { proxy in
            let sidebar = PaneSize(panes.inbox, automatic: min(530, proxy.size.width * 0.35),
                                   minimum: 304, maximum: proxy.size.width - 624)
            let reading = expanded && current != nil
            ZStack(alignment: onRight ? .trailing : .leading) {
                InboxSidebar(session: session, search: $searching,
                             commands: { panel = .commands }, activity: { panel = .activity })
                    .sidebarSize(sidebar, preferred: panes.$inbox, onRight: onRight)
                    .concealed(reading, along: .horizontal, size: sidebar.value)
                VStack(spacing: 0) {
                    if let warning = session.warning { banner(warning, caution: true) }
                    if let notice = session.notice { banner(notice, caution: false) }
                    if let item = current {
                        InboxDetail(session: session, item: item, workspace: workspace, expanded: $expanded,
                                    focusEvidence: focusEvidence,
                                    inspect: inspect, tutor: { perform(.tutor) },
                                    visualize: { perform(.visualize) }, open: { perform(.open) },
                                    markReady: { perform(.markReady) })
                            .id(item.evidenceKey)
                        InboxDock(session: session, item: item, enabled: enabled, perform: perform) {
                            panel = .activity
                        }
                    } else {
                        ContentUnavailableView {
                            Label(session.refreshing ? "Checking GitHub…" : "No PR selected", systemImage: "tray")
                        } description: {
                            Text(session.source != nil && session.repositories.isEmpty
                                ? "Choose repositories using the toolbar." : "Choose another queue or press ⌘K to find commands.")
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, studio.compact ? 6 : 12)
                .padding(onRight ? .leading : .trailing, studio.compact ? 6 : 12)
                .padding(onRight ? .trailing : .leading, reading ? (studio.compact ? 6 : 12) : sidebar.value)
            }
        }
        .background(studio.canvas)
        .onChange(of: current?.id) { if current == nil { expanded = false } }
        .onChange(of: expanded) { if expanded { searching = false } }
        .disabled(session.preview != nil)
        .accessibilityHidden(session.preview != nil)
        .overlay {
            if let draft = session.preview {
                ZStack {
                    Color.black.opacity(0.32).contentShape(Rectangle()).onTapGesture {}
                    ReviewComposer(draft: draft, stillCurrent: session.isCurrent(draft), cancel: { session.preview = nil }) { reviewed in
                        session.preview = nil
                        session.confirm(reviewed)
                    }
                    .studioPanel(cornerRadius: 22)
                    .compositingGroup().shadow(color: .black.opacity(0.25), radius: 22, y: 8)
                    .accessibilityAddTraits(.isModal)
                }
            }
        }
        .tint(studio.accent)
        .background(InboxKeys { event, editing in
            guard session.preview == nil, panel == nil,
                  let command = InboxCommand.shortcut(event, typing: editing || searching) else { return false }
            if command == .back && expanded {
                expanded = false
                return true
            }
            if enabled(command) { perform(command) }
            return true
        })
        .sheet(item: $panel) { sheet($0).tint(studio.accent) }
        .task(id: phase) {
            guard session.source != nil else { return }
            if phase == .active || session.updated == nil { session.refresh() }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(phase == .active ? 30 : 120)) }
                catch { return }
                session.refresh()
            }
        }
        .task(id: evidenceID) { await session.loadEvidence() }
        .task(id: session.queue.snoozes.values.min()) {
            guard let earliest = session.queue.snoozes.values.min() else { return }
            while earliest > .now {
                do { try await Task.sleep(for: .seconds(min(3600, max(0, earliest.timeIntervalSinceNow)))) }
                catch { return }
            }
            guard !Task.isCancelled else { return }
            session.queue.expireSnoozes(at: .now)
        }
        .onDisappear { session.cancelAnalysis() }
    }

    private func banner(_ message: String, caution: Bool) -> some View {
        let tint = caution ? StudioAccent.orange.color(dark: studio.dark) : studio.accent
        return HStack(spacing: 8) {
            Image(systemName: caution ? "exclamationmark.triangle" : "info.circle").foregroundStyle(tint)
            Text(verbatim: message).lineLimit(2).help(message)
            Spacer(minLength: 0)
            if let retry = session.retryAfter, retry > .now { Text(retry, style: .time) }
            else if caution { Button("Refresh") { session.refresh() }.disabled(session.refreshing) }
            else {
                Button("Activity") { panel = .activity }
                IconButton(title: "Dismiss", systemImage: "xmark") { session.notice = nil }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4).frame(minHeight: 36).font(.callout)
        .background(tint.opacity(0.09), in: .rect(cornerRadius: 12))
        .padding(.bottom, studio.compact ? 6 : 10)
    }

    private func inspect(_ file: ChangedFile, _ line: Int?) {
        guard let files = session.files, files.contains(file) else { return }
        panel = .patch(files, file, line.map { PatchReference(path: file.path, line: $0) })
    }

    private func enabled(_ action: InboxCommand) -> Bool {
        switch action {
        case .approve, .changes, .comment: session.draft(.comment) != nil
        case .snooze: current.map { session.queue.marks[$0.revision]?.needsAttention != true &&
            session.queue.marks[$0.revision] != .sending } ?? false
        case .next, .previous: !session.queue.visible.isEmpty
        case .evidence, .diff: session.files?.isEmpty == false
        case .open, .visualize, .tutor: current != nil && !workspace.applying
        case .markReady: current.map { session.canPrepare($0, in: workspace) } ?? false
        case .refresh: session.source != nil && !session.refreshing && (session.retryAfter ?? .distantPast) <= .now
        case .new: !session.queue.arrivals.isEmpty
        default: true
        }
    }

    private func perform(_ action: InboxCommand) {
        guard enabled(action) else { return }
        if action == .filter { expanded = false }
        searching = action == .filter
        panel = nil
        switch action {
        case .review: session.queue.choose(.review)
        case .waiting: session.queue.choose(.waiting)
        case .snoozed: session.queue.choose(.snoozed)
        case .all: session.queue.choose(.all)
        case .new: session.queue.revealArrivals()
        case .filter: break
        case .next: session.queue.move(1)
        case .previous: session.queue.move(-1)
        case .commands: panel = .commands
        case .activity: panel = .activity
        case .refresh: session.refresh()
        case .evidence: focusEvidence += 1
        case .back: back()
        case .diff: if let file = session.files?.first { inspect(file, nil) }
        case .open: if let current { open(current.pull, nil) }
        case .markReady: if let current { panel = .ready(current) }
        case .tutor:
            guard let current else { return }
            open(current.pull, nil)
            if workspace.selected == current.pull { workspace.tutor.show(selection: nil) }
        case .visualize: if let current { panel = .styles(current) }
        case .snooze:
            guard let current else { return }
            if session.queue.snoozes[current.revision] != nil { session.snooze(until: nil) }
            else { panel = .snooze(current) }
        case .approve, .changes, .comment:
            let verdict: ReviewVerdict = action == .approve ? .approve : action == .changes ? .changes : .comment
            session.preview = session.draft(verdict)
        }
    }

    @ViewBuilder private func sheet(_ panel: Panel) -> some View {
        switch panel {
        case .commands: InboxPalette(enabled: enabled, perform: perform)
        case .ready(let item): InboxReady(session: session, item: item, workspace: workspace)
        case .activity: ReviewActivity(session: session)
        case .patch(let files, let file, let link): PatchViewer(files: files, selected: file, citation: link)
        case .snooze(let item):
            SnoozeOptions(title: item.pull.title) { date in
                self.panel = nil
                if current?.revision == item.revision, date > .now { session.snooze(until: date) }
                else { session.notice = "This revision or time changed. Choose a new snooze." }
            }
        case .styles(let item):
            VisualOptions { style in
                self.panel = nil
                if current?.evidenceKey == item.evidenceKey { open(item.pull, style) }
                else { session.notice = "The PR changed. Reopen the latest revision." }
            }
        }
    }
}

struct InboxDock: View {
    let session: AgentSession
    let item: InboxItem
    let enabled: (InboxCommand) -> Bool
    let perform: (InboxCommand) -> Void
    let activity: () -> Void
    @Environment(\.studio) private var studio

    var body: some View {
        HStack(spacing: 4) {
            if session.source == nil {
                Label("Sample · Reviews disabled", systemImage: "lock")
                    .font(.callout).foregroundStyle(Color(white: studio.dark ? 0.78 : 0.32)).padding(.horizontal, 10)
            } else if session.draft(.comment) != nil {
                action(.approve)
                action(.changes)
                action(.comment)
            } else {
                let mark = session.queue.marks[item.revision]
                if mark == .sending || mark == .uncertain {
                    Button(mark == .sending ? "Sending · Activity" : "Check unconfirmed review", action: activity)
                } else {
                    Button("Refresh to review") { session.refresh() }
                }
            }
            Divider().frame(height: 18).opacity(0.45).padding(.horizontal, 5)
            action(.diff, "Diff")
            action(.snooze, session.queue.snoozes[item.revision] != nil ? "Wake" : "Snooze")
        }
        .fixedSize().padding(6).studioGlass(cornerRadius: 18)
        .padding(.vertical, studio.compact ? 6 : 10).frame(maxWidth: .infinity)
    }

    private func action(_ command: InboxCommand, _ title: String? = nil) -> some View {
        InboxAction(title: title ?? command.rawValue, command: command, prominent: command == .approve) {
            perform(command)
        }
        .disabled(!enabled(command))
    }
}
