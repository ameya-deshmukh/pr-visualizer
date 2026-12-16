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
    @Environment(\.studio) private var studio
    private var accent: Color { studio.accent }
    private var queue: TriageQueue { session.queue }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: studio.compact ? 8 : 12) {
                HStack(spacing: 8) {
                    Image(systemName: "tray.full.fill").font(.title3).foregroundStyle(accent)
                    Text("Agent Inbox").font(.system(size: studio.compact ? 17 : 20, weight: .semibold))
                    if session.source == nil { Text("Sample").font(.caption).foregroundStyle(.secondary) }
                    Spacer(minLength: 0)
                    if !queue.arrivals.isEmpty {
                        Button("\(queue.arrivals.count) new") { session.queue.revealArrivals() }
                            .buttonStyle(.borderless).font(.callout.bold())
                    }
                    IconButton(title: "Refresh", systemImage: "arrow.clockwise") { session.refresh() }
                        .help("Refresh (⌘R)").disabled(session.refreshing || session.source == nil)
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
                            InboxShortcut(key: "⌘F")
                        }
                    }
                    .foregroundStyle(.secondary)
                    Divider().frame(height: 15)
                    Menu {
                        filters
                    } label: {
                        Image(systemName: queue.filtered ? "line.3.horizontal.decrease.circle.fill" : "slider.horizontal.3")
                            .foregroundStyle(queue.filtered ? accent : Color.secondary)
                    }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Filter by repository, agent, CI or risk")
                    .accessibilityLabel("Filters")
                }
                .padding(.horizontal, 12).frame(height: studio.compact ? 30 : 35)
                .background(.primary.opacity(0.05), in: .rect(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(search.wrappedValue ? accent : Color.primary.opacity(0.07)))
                let labels = [queue.repository, queue.agent, queue.ci, queue.risk?.rawValue].compactMap { $0 }
                if !labels.isEmpty {
                    Text(verbatim: labels.joined(separator: "  ·  ")).font(.caption).foregroundStyle(accent)
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                }
                InboxTabs(selected: queue.split, counts: InboxSplit.allCases.map { queue.rows(in: $0).count }) { split in
                    search.wrappedValue = false
                    session.queue.choose(split)
                }
            }
            .padding(.horizontal, 14).padding(.top, studio.compact ? 10 : 16).padding(.bottom, 4)
            rows
            Divider()
            HStack(spacing: 10) {
                Button(action: activity) {
                    let attention = !queue.attention.isEmpty || session.history.contains { $0.deliveryIssue || $0.reviewID == nil }
                    Label(attention ? "Check activity" : "Activity", systemImage: attention ? "exclamationmark.circle" : "clock")
                        .foregroundStyle(attention ? StudioAccent.orange.color(dark: studio.dark) : .secondary)
                }
                Spacer()
                if session.refreshing { Text("Updating…") }
                else if let updated = session.updated { Text(updated, style: .time) }
                Button(action: commands) { InboxShortcut(key: "⌘K") }.help("Find actions and shortcuts")
                    .accessibilityLabel("Find commands")
            }
            .font(.callout).foregroundStyle(.secondary).buttonStyle(.plain).padding(.horizontal, 16).frame(height: 44)
        }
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
                                     status: queue.status(item), priority: queue.priority(item),
                                     attention: item.stale || queue.marks[item.revision]?.needsAttention == true)
                        }
                        .buttonStyle(.plain).id(item.id)
                        .accessibilityAddTraits(item.id == queue.selectedID ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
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

struct InboxShortcut: View {
    let key: String

    var body: some View {
        Text(verbatim: key).font(.system(size: 11, weight: .medium, design: .rounded))
            .padding(.horizontal, 4).frame(minWidth: 18, minHeight: 18)
            .background(.primary.opacity(0.055), in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.1)))
            .fixedSize()
    }
}

struct InboxTabs: View {
    let selected: InboxSplit
    let counts: [Int]
    let choose: (InboxSplit) -> Void
    @Environment(\.studio) private var studio

    var body: some View {
        HStack(spacing: 1) {
            ForEach(Array(zip(InboxSplit.allCases, counts)), id: \.0) { group, count in
                let active = group == selected
                Button { choose(group) } label: {
                    HStack(spacing: 3) {
                        Text(verbatim: group.rawValue).fontWeight(active ? .semibold : .medium)
                        Text("\(count)").monospacedDigit().opacity(active ? 0.95 : 0.7)
                    }
                    .font(.system(size: 11.5)).lineLimit(1).minimumScaleFactor(0.85)
                    .padding(.horizontal, counts.contains { $0 >= 100 } ? 4 : 8)
                    .frame(minHeight: studio.compact ? 25 : 29)
                    .foregroundStyle(active ? studio.onAccent : Color(white: studio.dark ? 0.94 : 0.15))
                    .background(active ? studio.accent : .clear, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
                if group != .all { Spacer(minLength: 0) }
            }
        }
        .padding(4).studioGlass(cornerRadius: 19)
    }
}

struct InboxChecks: View {
    let item: InboxItem
    @Environment(\.studio) private var studio

    var body: some View {
        let warning = StudioAccent.orange.color(dark: studio.dark)
        let passing = StudioAccent.jade.color(dark: studio.dark)
        HStack(spacing: 4) {
            Image(systemName: item.ci == "Passed" ? "checkmark.circle.fill" : item.ci == "Failed" ? "xmark.circle.fill" : "circle.dotted")
                .foregroundStyle(item.ci == "Passed" ? passing : item.ci == "Failed" ? warning : .secondary)
                .accessibilityHidden(true)
            Text(verbatim: "CI " + item.ci.lowercased()).foregroundStyle(item.ci == "Failed" ? warning : .secondary)
        }.fixedSize()
    }
}

struct InboxRow: View {
    let item: InboxItem
    let oneOwner: Bool
    let selected: Bool
    let status: String
    let priority: ReviewRisk
    var attention = false
    @Environment(\.studio) private var studio
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        let warning = StudioAccent.orange.color(dark: studio.dark)
        VStack(alignment: .leading, spacing: studio.compact ? 4 : 7) {
            HStack(spacing: 6) {
                let repository = item.pull.repository
                Text(verbatim: oneOwner ? (repository as NSString).lastPathComponent : repository)
                    .truncationMode(.middle).help(repository).accessibilityLabel(repository).fontWeight(.semibold)
                Text("#\(item.pull.number)").fixedSize().monospacedDigit()
                Spacer(minLength: 0)
                if status != item.agent, item.brief != nil {
                    Text(verbatim: item.agent).lineLimit(1).frame(maxWidth: 64, alignment: .trailing).help(item.agent)
                    Text("·")
                }
                Text(verbatim: status).foregroundStyle(attention ? warning : selected ? studio.accent : Color.secondary)
                    .layoutPriority(1).help(status)
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
            Text(verbatim: item.pull.title).font(.system(size: studio.compact ? 13 : 14, weight: .semibold))
                .lineLimit(2).lineSpacing(1).multilineTextAlignment(.leading).help(item.pull.title)
            HStack(spacing: 6) {
                InboxChecks(item: item)
                Text("·")
                Text(verbatim: priority.level.rawValue + " risk").help(priority.reason)
                    .foregroundStyle(priority.level == .elevated ? warning : .secondary)
                Spacer(minLength: 0)
                if let facts = item.facts {
                    Text(verbatim: "+\(facts.additions)  −\(facts.deletions)").monospacedDigit()
                }
            }
            .font(.system(size: 11)).lineLimit(1).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 15).padding(.vertical, studio.rowInset).frame(maxWidth: .infinity, alignment: .leading)
        .background(selected ? studio.surface : Color.primary.opacity(hovering ? 0.045 : 0), in: shape)
        .background {
            if selected { shape.fill(.black.opacity(0.08)).shadow(radius: 6, y: 2) }
        }
        .overlay {
            if selected { shape.strokeBorder(studio.accent.opacity(studio.highContrast ? 0.85 : 0.32)) }
        }
        .overlay(alignment: .leading) {
            if selected { Capsule().fill(studio.accent).frame(width: 3, height: 25).padding(.leading, 1) }
        }
        .contentShape(shape).onHover { hovering = $0 }.padding(.vertical, 2)
    }
}
