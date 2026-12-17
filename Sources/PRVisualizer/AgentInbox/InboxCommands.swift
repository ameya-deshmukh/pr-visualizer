import PRCore
import SwiftUI

enum InboxCommand: String, CaseIterable {
    case next = "Next pull request", previous = "Previous pull request"
    case approve = "Looks good", changes = "Needs changes", comment = "Comment", snooze = "Snooze or wake"
    case evidence = "Focus evidence", diff = "Inspect diff", visualize = "Choose a visualization", open = "Full review"
    case tutor = "Socratic tutor"
    case markReady = "Mark ready for review…"
    case review = "Review queue", waiting = "Waiting queue", snoozed = "Snoozed queue", all = "All pull requests"
    case new = "Show new arrivals", activity = "Review activity", filter = "Filter pull requests", refresh = "Refresh"
    case commands = "Find commands", back = "Back to visualizer"

    var key: String {
        switch self {
        case .next: "J"
        case .previous: "K"
        case .approve: "A"
        case .changes: "R"
        case .comment: "C"
        case .snooze: "S"
        case .evidence: "E"
        case .diff: "D"
        case .visualize: "V"
        case .tutor: "T"
        case .markReady: "M"
        case .open: "↩"
        case .review: "1"
        case .waiting: "2"
        case .snoozed: "3"
        case .all: "4"
        case .activity: "H"
        case .new: "N"
        case .filter: "⌘F"
        case .refresh: "⌘R"
        case .commands: "⌘K"
        case .back: "Esc"
        }
    }

    static func matches(_ query: String) -> [InboxCommand] {
        let items = allCases.filter { $0 != .commands }
        guard !query.isEmpty else { return items }
        let exact = items.filter { $0.key == query.uppercased() }
        return exact + items.filter { !exact.contains($0) && $0.rawValue.localizedCaseInsensitiveContains(query) }
    }

    static func shortcut(_ event: NSEvent, typing: Bool) -> InboxCommand? {
        let mods = event.modifierFlags.intersection([.shift, .control, .command, .option])
        let key = event.charactersIgnoringModifiers?.uppercased() ?? ""
        if mods == .command {
            return [.commands, .filter, .refresh].first { $0.key == "⌘" + key }
        }
        guard !typing else { return nil }
        if key == "?" && (mods.isEmpty || mods == .shift) { return .commands }
        guard mods.isEmpty else { return nil }
        let action: InboxCommand? = switch event.keyCode {
        case 125: .next
        case 126: .previous
        case 36, 76: .open
        case 53: .back
        default: allCases.first { $0.key == key }
        }
        if event.isARepeat && action != .next && action != .previous { return nil }
        return action
    }
}

struct InboxAction: View {
    let title: String
    let command: InboxCommand
    var prominent = false
    let action: () -> Void
    @Environment(\.studio) private var studio
    @State private var hovering = false

    var body: some View {
        let ink = Color(white: studio.dark ? 0.94 : 0.15)
        let idle = command == .open || command == .visualize || command == .tutor ? 0.045 : 0.0
        Button(action: action) {
            HStack(spacing: 7) {
                Text(verbatim: title)
                InboxShortcut(key: command.key).opacity(prominent ? 0.95 : 0.7)
            }
            .font(.callout.weight(.medium)).foregroundStyle(prominent ? studio.onAccent : ink)
            .fixedSize().padding(.horizontal, 10).frame(height: studio.compact ? 28 : 32)
            .background(prominent ? studio.accent.opacity(hovering ? 0.88 : 1) : ink.opacity(hovering ? 0.11 : idle),
                        in: .rect(cornerRadius: 11))
            .contentShape(.rect(cornerRadius: 11))
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
    }
}

struct InboxKeys: NSViewRepresentable {
    let handle: (NSEvent, Bool) -> Bool

    final class Listener: NSView {
        var handle: ((NSEvent, Bool) -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window, window === event.window, window.isKeyWindow, window.attachedSheet == nil
                else { return event }
                let typing = (window.firstResponder as? NSTextView)?.isEditable == true
                return handle?(event, typing) == true ? nil : event
            }
        }

        func stop() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }

    func makeNSView(context: Context) -> Listener { Listener() }
    func updateNSView(_ view: Listener, context: Context) { view.handle = handle }
    static func dismantleNSView(_ view: Listener, coordinator: ()) { view.stop() }
}

struct InboxPalette: View {
    let enabled: (InboxCommand) -> Bool
    let perform: (InboxCommand) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studio) private var studio
    @State private var query = ""
    @State private var index = 0
    @FocusState private var searching: Bool

    private var matches: [InboxCommand] {
        InboxCommand.matches(query)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(studio.accent)
                TextField("Find a command…", text: $query).textFieldStyle(.plain).focused($searching)
                    .font(.system(size: 15))
                    .onChange(of: query) { index = 0 }
                    .onSubmit {
                        if matches.indices.contains(index), enabled(matches[index]) { perform(matches[index]) }
                    }
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 12).frame(height: 42)
            .studioPanel(cornerRadius: 14)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(Array(matches.enumerated()), id: \.element) { offset, action in
                            Button { perform(action) } label: {
                                HStack {
                                    Text(verbatim: action.rawValue).fontWeight(index == offset ? .semibold : .regular)
                                    Spacer()
                                    InboxShortcut(key: action.key).foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 12).frame(height: studio.compact ? 28 : 36)
                                .foregroundStyle(index == offset ? studio.accent : Color.primary)
                                .background(index == offset ? studio.accent.opacity(0.10) : .clear, in: .rect(cornerRadius: 10))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).disabled(!enabled(action)).id(offset)
                            .accessibilityAddTraits(index == offset ? .isSelected : [])
                        }
                        if matches.isEmpty { Text("No matching commands").foregroundStyle(.secondary).padding() }
                    }
                }
                .onChange(of: index) { reader.scrollTo(index) }
            }
            HStack(spacing: 6) {
                InboxShortcut(key: "↑ ↓")
                Text("Choose")
                Spacer()
                InboxShortcut(key: "↩")
                Text("Open")
                Spacer()
                InboxShortcut(key: "⌘↩")
                Text("Confirm in review")
            }
            .padding(.horizontal, 8).font(.callout).foregroundStyle(.secondary)
        }
        .padding(16).frame(width: 440, height: 418).onAppear { searching = true }
        .background(studio.canvas)
        .background(InboxKeys { event, _ in
            guard event.keyCode == 125 || event.keyCode == 126 else { return false }
            index = max(0, min(matches.count - 1, index + (event.keyCode == 125 ? 1 : -1)))
            return true
        })
    }
}

struct SnoozeOptions: View {
    let title: String
    let choose: (Date) -> Void
    @State private var custom = Date.now.addingTimeInterval(7200)
    @State private var picking = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studio) private var studio

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Snooze this revision", systemImage: "moon").font(.title2.bold())
            Text(verbatim: title).lineLimit(2).foregroundStyle(.secondary).help(title)
            HStack {
                Button { choose(Date.now.addingTimeInterval(3600)) } label: { option("1", "In an hour") }
                    .keyboardShortcut(picking ? nil : KeyboardShortcut("1", modifiers: []))
                Button {
                    let day = Calendar.current.startOfDay(for: .now)
                    if let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: day),
                       let morning = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) {
                        choose(morning)
                    }
                } label: { option("2", "Tomorrow at 9 AM") }
                    .keyboardShortcut(picking ? nil : KeyboardShortcut("2", modifiers: []))
                if !picking {
                    Button { picking = true } label: { option("3", "Custom…") }.keyboardShortcut("3", modifiers: [])
                }
            }
            if picking { DatePicker("Custom", selection: $custom, in: Date.now...) }
            Divider()
            HStack {
                Text("A new commit wakes it early.").font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                if picking {
                    Button("Snooze") { choose(custom) }.keyboardShortcut(.defaultAction).disabled(custom <= .now)
                }
            }
        }.padding(22).frame(width: 440).background(studio.canvas)
    }

    private func option(_ number: String, _ label: String) -> some View {
        HStack(spacing: 5) {
            if !picking { InboxShortcut(key: number).foregroundStyle(.secondary) }
            Text(verbatim: label).font(.callout.weight(.medium))
        }.fixedSize().padding(.vertical, 3)
    }
}

struct VisualOptions: View {
    let select: (VisualMode) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studio) private var studio

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Choose a visualization").font(.title2.bold())
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Text("Opens the full review. Generation starts when you choose Visualize there.")
                .font(.callout).foregroundStyle(.secondary)
            ForEach(Array(VisualMode.allCases.enumerated()), id: \.element) { index, mode in
                Divider()
                Button { select(mode) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: mode.label.systemImage).font(.title3)
                            .frame(width: 32, height: 32).foregroundStyle(studio.accent)
                            .background(studio.accent.opacity(0.08), in: .rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: mode.label.title).fontWeight(.medium)
                            Text(verbatim: mode.label.help).font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer()
                        InboxShortcut(key: String(index + 1)).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: [])
            }
        }.padding(22).frame(width: 474).background(studio.canvas)
    }
}
