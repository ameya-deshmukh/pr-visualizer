import PRCore
import SwiftUI

struct ReviewComposer: View {
    let draft: ReviewDraft
    let stillCurrent: Bool
    let submit: (ReviewDraft) -> Void
    @State private var editor: ReviewEditor
    @State private var expanded = false
    @FocusState private var editingNote: Bool
    let cancel: () -> Void
    @Environment(\.studio) private var studio

    init(draft: ReviewDraft, stillCurrent: Bool, cancel: @escaping () -> Void, submit: @escaping (ReviewDraft) -> Void) {
        self.draft = draft
        self.stillCurrent = stillCurrent
        self.submit = submit
        self.cancel = cancel
        _editor = State(initialValue: ReviewEditor(draft))
    }

    private var accent: Color { studio.accent }
    private var pull: PullRequest { draft.pull }

    var body: some View {
        let issue = editor.issue(stillCurrent: stillCurrent)
        VStack(alignment: .leading, spacing: studio.compact ? 12 : 16) {
            header
            if draft.verdict == .changes { reasons }
            VStack(alignment: .leading, spacing: 6) {
                Text(draft.verdict == .approve ? "Note (optional)" : "Review note").font(.headline)
                TextField(editor.needsReason ? "Choose a reason above to start your note…" : "Write a note for the author…",
                          text: $editor.note, axis: .vertical)
                    .disabled(editor.needsReason)
                    .textFieldStyle(.plain).lineLimit(expanded ? 5 : 3, reservesSpace: true).focused($editingNote)
                    .padding(12).background(.primary.opacity(0.035), in: .rect(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(editingNote ? accent : .secondary.opacity(0.32)))
                    .accessibilityLabel("Review note")
            }
            preview
            Divider()
            HStack(spacing: 9) {
                if let issue {
                    Text(verbatim: issue).font(.callout)
                        .foregroundStyle(stillCurrent ? Color.secondary : StudioAccent.orange.color(dark: studio.dark))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button("Cancel", action: cancel).keyboardShortcut(expanded ? nil : .cancelAction)
                Button {
                    if let confirmed = editor.confirm(stillCurrent: stillCurrent) { submit(confirmed) }
                } label: {
                    HStack(spacing: 8) {
                        Text(verbatim: editor.action)
                        InboxShortcut(key: "⌘↩").accessibilityHidden(true)
                    }.fixedSize()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(PrimaryActionStyle(accent: accent, foreground: studio.onAccent))
                .disabled(issue != nil || editor.submitted)
            }
        }
        .padding(22).frame(width: expanded ? 800 : 552)
        .onAppear { editingNote = !editor.needsReason }
        .onExitCommand {
            if expanded { expanded = false }
            else { cancel() }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(verbatim: draft.verdict.rawValue).font(.system(size: 20, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                if draft.event == "COMMENT", draft.verdict != .comment {
                    Text("Comment only").font(.callout.weight(.medium)).foregroundStyle(accent)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(accent.opacity(0.1), in: Capsule())
                }
                Spacer()
                Text(verbatim: "@\(draft.account)").foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                ExpandButton(name: "review note", expanded: expanded) { expanded.toggle() }
                    .keyboardShortcut(expanded ? .cancelAction : nil)
            }
            Text(verbatim: "\(pull.repository)  #\(pull.number)").font(.callout.weight(.medium)).foregroundStyle(accent)
                .lineLimit(1).truncationMode(.middle).help(pull.id)
            Text(verbatim: pull.title).font(.headline).lineLimit(2).help(pull.title)
            HStack(spacing: 8) {
                branch(pull.head, pull.headSHA)
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                branch(pull.base, draft.baseSHA)
            }
            .font(.system(.callout, design: .monospaced))
        }
    }

    private func branch(_ ref: String, _ sha: String) -> some View {
        HStack(spacing: 5) {
            Text(verbatim: ref).lineLimit(1).truncationMode(.middle).help(ref)
            Text(verbatim: String(sha.prefix(8))).foregroundStyle(.secondary).fixedSize().help(sha)
        }
    }

    private var reasons: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Reason").font(.headline)
            HStack(spacing: 6) {
                ForEach(Array(ReviewReason.allCases.enumerated()), id: \.element) { index, reason in
                    let chosen = editor.reason == reason
                    Button {
                        editor.reason = reason
                        Task { @MainActor in editingNote = true }
                    } label: {
                        HStack(spacing: 4) {
                            InboxShortcut(key: String(index + 1)).foregroundStyle(.secondary)
                            Text(verbatim: reason.rawValue)
                        }
                        .font(.callout.weight(.medium)).foregroundStyle(chosen ? accent : Color.primary)
                        .fixedSize().padding(.horizontal, 5)
                        .frame(maxWidth: .infinity, minHeight: studio.compact ? 28 : 32)
                        .background(chosen ? accent.opacity(0.10) : .primary.opacity(0.04), in: .rect(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(chosen ? accent.opacity(0.6) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .keyboardShortcut(editingNote ? nil : KeyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: []))
                }
            }
        }
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("GitHub preview").font(.headline)
                Spacer()
                Label("Run IDs and routing stay on this Mac.", systemImage: "lock")
                    .font(.caption).foregroundStyle(.secondary)
            }
            ScrollView {
                Text(verbatim: editor.preview.body).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 66).padding(12)
            .background(accent.opacity(0.06), in: .rect(cornerRadius: 12))
        }
    }
}

struct ReviewEditor {
    private let initial: ReviewDraft
    var reason: ReviewReason?
    var note: String
    private(set) var submitted = false
    var needsReason: Bool { initial.verdict == .changes && reason == nil }

    init(_ draft: ReviewDraft) {
        initial = draft
        reason = draft.reason
        note = draft.note
    }

    var preview: ReviewDraft {
        ReviewDraft(pull: initial.pull, baseSHA: initial.baseSHA, account: initial.account,
                    verdict: initial.verdict, note: note, reason: reason, agent: initial.agent)
    }

    var action: String {
        switch initial.event {
        case "APPROVE": "Approve PR"
        case "REQUEST_CHANGES": "Request changes"
        default: "Post comment"
        }
    }

    func issue(stillCurrent: Bool) -> String? {
        guard stillCurrent else { return "The review changed. Reopen the latest revision before sending." }
        return preview.issue
    }

    mutating func confirm(stillCurrent: Bool) -> ReviewDraft? {
        guard !submitted, issue(stillCurrent: stillCurrent) == nil else { return nil }
        submitted = true
        return preview
    }
}
