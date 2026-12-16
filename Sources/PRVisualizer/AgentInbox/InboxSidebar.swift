import PRCore
import SwiftUI

extension TriageQueue {
    var filtered: Bool { repository != nil || agent != nil || ci != nil || risk != nil || !query.isEmpty }

    mutating func resetFilters() {
        repository = nil
        agent = nil
        ci = nil
        risk = nil
        query = ""
        selectFirst()
    }

    mutating func choose(_ group: InboxSplit) {
        split = group
        selectFirst()
    }

    func status(_ item: InboxItem) -> String {
        if item.stale { return "Offline" }
        if section(item) == .snoozed { return "Snoozed" }
        switch marks[item.revision] {
        case .sending: return "Sending"
        case .uncertain: return "Unconfirmed"
        case .rejected: return "Not sent"
        case .sent(let verdict): return verdict.rawValue
        case nil: return returned.contains(item.id) ? "Returned" : item.waiting ?? item.agent
        }
    }
}

struct InboxSidebar: View {
    @Bindable var session: AgentSession
    var search: FocusState<Bool>.Binding
    let commands: () -> Void
    let activity: () -> Void
    @Environment(\.colorScheme) private var scheme
    private var accent: Color { VisualMode.sketchbook.accent(in: scheme) }
    private var queue: TriageQueue { session.queue }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "tray.full.fill").foregroundStyle(accent)
                    Text("Agent Inbox").font(.title3.bold())
                    if session.source == nil { Text("Sample").font(.caption).foregroundStyle(.secondary) }
                    Spacer(minLength: 0)
                    if !queue.arrivals.isEmpty {
                        Button("\(queue.arrivals.count) new") { session.queue.revealArrivals() }
                            .buttonStyle(.borderless).font(.callout.bold())
                    }
                    IconButton(title: "Refresh", systemImage: "arrow.clockwise") { session.refresh() }
                        .help("Refresh (⌘R)").disabled(session.refreshing || session.source == nil)
                }
                HStack(spacing: 4) {
                    ForEach(InboxSplit.allCases, id: \.self) { group in
                        let selected = queue.split == group
                        let count = queue.rows(in: group).count
                        Button {
                            search.wrappedValue = false
                            session.queue.choose(group)
                        } label: {
                            HStack(spacing: 4) {
                                Text(verbatim: group.rawValue).fontWeight(.medium)
                                Text("\(count)").monospacedDigit().opacity(0.82)
                            }
                            .font(.system(size: 11)).lineLimit(1).minimumScaleFactor(0.88)
                            .padding(.horizontal, 5).frame(minHeight: 27)
                            .background(selected ? accent.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 7))
                            .foregroundStyle(selected ? accent : Color.secondary)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                        if group != .all { Spacer(minLength: 0) }
                    }
                }
                HStack(spacing: 8) {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                        TextField("Filter pull requests", text: Binding(get: { queue.query }, set: {
                            session.queue.query = $0
                            session.queue.selectFirst()
                        }))
                            .textFieldStyle(.plain).foregroundStyle(.primary).focused(search)
                            .onSubmit { search.wrappedValue = false }
                            .onExitCommand { search.wrappedValue = false }
                        if queue.filtered {
                            IconButton(title: "Clear filters", systemImage: "xmark.circle.fill", size: 20) {
                                session.queue.resetFilters()
                            }
                        } else {
                            Text("⌘F").font(.caption)
                        }
                    }
                    .padding(.horizontal, 9).frame(height: 30).foregroundStyle(.secondary)
                    .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 7))
                    Menu {
                        filters
                    } label: {
                        Image(systemName: queue.filtered ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                            .foregroundStyle(queue.filtered ? accent : .secondary)
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Filter by repository, agent, CI or risk")
                    .accessibilityLabel("Filters")
                }
                let labels = [queue.repository, queue.agent, queue.ci, queue.risk?.rawValue].compactMap { $0 }
                if !labels.isEmpty {
                    Text(verbatim: labels.joined(separator: "  ·  ")).font(.caption).foregroundStyle(accent)
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            Divider()
            rows
            Divider()
            HStack(spacing: 10) {
                Button(action: activity) {
                    let attention = !queue.attention.isEmpty || session.history.contains { $0.deliveryIssue || $0.reviewID == nil }
                    Label(attention ? "Check activity" : "Activity", systemImage: attention ? "exclamationmark.circle" : "clock")
                        .foregroundStyle(attention ? Color.orange : .secondary)
                }
                Spacer()
                if session.refreshing { Text("Updating…") }
                else if let updated = session.updated { Text(updated, style: .time) }
                Button("⌘K", action: commands).fontWeight(.medium).help("Find actions and shortcuts")
            }
            .font(.callout).foregroundStyle(.secondary).buttonStyle(.plain).padding(.horizontal, 16).frame(height: 44)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder private var filters: some View {
        options("Repository", queue.items.map(\.pull.repository), $session.queue.repository)
        options("Agent", queue.items.map(\.agent), $session.queue.agent)
        options("CI", queue.items.map(\.ci), $session.queue.ci)
        Picker("Risk", selection: Binding(get: { queue.risk }, set: {
            session.queue.risk = $0
            session.queue.selectFirst()
        })) {
            Text("Any").tag(nil as ReviewRisk.Level?)
            ForEach(ReviewRisk.Level.allCases, id: \.self) { level in
                Text(verbatim: level.rawValue).tag(Optional(level))
            }
        }.pickerStyle(.menu)
        Divider()
        Button("Clear filters") { session.queue.resetFilters() }.disabled(!queue.filtered)
    }

    private func options(_ label: String, _ values: [String], _ selection: Binding<String?>) -> some View {
        Picker(label, selection: Binding(get: { selection.wrappedValue }, set: {
            selection.wrappedValue = $0
            session.queue.selectFirst()
        })) {
            Text("Any").tag(nil as String?)
            ForEach(Set(values).sorted(), id: \.self) { value in
                Text(verbatim: value).tag(Optional(value))
            }
        }.pickerStyle(.menu)
    }

    private var rows: some View {
        let rows = queue.visible
        let oneOwner = Set(queue.items.map { $0.pull.repository.split(separator: "/").first }).count == 1
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { item in
                        Button {
                            search.wrappedValue = false
                            session.queue.select(item)
                        } label: {
                            InboxRow(item: item, oneOwner: oneOwner, selected: item.id == queue.selectedID,
                                     status: queue.status(item), priority: queue.priority(item), accent: accent)
                        }
                        .buttonStyle(.plain).id(item.id)
                        .accessibilityAddTraits(item.id == queue.selectedID ? .isSelected : [])
                    }
                }
                .padding(8)
            }
            .onChange(of: queue.selectedID, initial: true) {
                if let selected = queue.selectedID { reader.scrollTo(selected) }
            }
            .overlay {
                if rows.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray").font(.title)
                        Text(session.refreshing ? "Checking GitHub…" : queue.filtered ? "No matching PRs" : "This queue is empty")
                        if queue.filtered { Button("Clear filters") { session.queue.resetFilters() } }
                        else if !queue.items.isEmpty { Button("See all") { session.queue.choose(.all) } }
                    }.foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct InboxRow: View {
    let item: InboxItem
    let oneOwner: Bool
    let selected: Bool
    let status: String
    let priority: ReviewRisk
    let accent: Color
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                let repository = item.pull.repository
                Text(verbatim: oneOwner ? (repository as NSString).lastPathComponent : repository)
                    .truncationMode(.middle).help(repository).accessibilityLabel(repository)
                Text("#\(item.pull.number)").fixedSize().monospacedDigit()
                Spacer(minLength: 0)
                if status != item.agent, item.brief != nil {
                    Text(verbatim: item.agent).lineLimit(1).frame(maxWidth: 60, alignment: .trailing)
                }
                Text(verbatim: status).foregroundStyle(selected ? accent : .secondary)
                    .layoutPriority(1)
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            Text(verbatim: item.pull.title).font(.system(size: 13, weight: .semibold))
                .lineLimit(2).multilineTextAlignment(.leading).help(item.pull.title)
            HStack(spacing: 6) {
                Image(systemName: item.ci == "Passed" ? "checkmark.circle" : item.ci == "Failed" ? "xmark.circle" : "circle.dotted")
                    .foregroundStyle(item.ci == "Passed" ? accent : item.ci == "Failed" ? .orange : .secondary)
                Text(verbatim: "CI " + item.ci.lowercased())
                Text("·")
                Text(verbatim: priority.level.rawValue + " risk").help(priority.reason)
                    .foregroundStyle(priority.level == .elevated ? Color.orange : .secondary)
                Spacer(minLength: 0)
                if let facts = item.facts {
                    Text(verbatim: "+\(facts.additions)  −\(facts.deletions)").monospacedDigit()
                }
            }
            .font(.system(size: 11)).lineLimit(1).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? accent.opacity(0.11) : .primary.opacity(hovering ? 0.045 : 0), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? accent.opacity(0.25) : .clear))
        .contentShape(Rectangle()).onHover { hovering = $0 }.padding(.vertical, 2)
    }
}
