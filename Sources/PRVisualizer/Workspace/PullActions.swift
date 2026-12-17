import PRCore
import SwiftUI

struct ActionRequest: Identifiable {
    let target: MergeTarget
    var report: ReviewReadiness?
    var id: String { target.pull.id }
}

private extension MergeTarget {
    func tint(_ studio: StudioTheme) -> Color {
        switch state {
        case .ready: studio.accent
        case .draft where canMarkReady: studio.accent
        case .unstable, .conflicts: StudioAccent.orange.color(dark: studio.dark)
        default: StudioAccent.graphite.color(dark: studio.dark)
        }
    }

    var action: (title: String, icon: String) {
        switch state {
        case .ready: ("Squash & merge", "arrow.triangle.merge")
        case .unstable: ("Squash & merge", "exclamationmark.triangle")
        case .conflicts: ("Resolve conflicts", "arrow.triangle.branch")
        case .behind: ("Update branch", "arrow.triangle.2.circlepath")
        case .draft: (canMarkReady ? "Mark ready…" : "Draft", "circle.dashed")
        case .blocked: ("Check blockers", "lock")
        case .checking: ("Check status", "clock")
        case .closed: ("Closed", "xmark.circle")
        }
    }

    var explanation: String {
        switch state {
        case .ready, .unstable:
            "GitHub will add one commit to \(pull.base) and close this PR. You’ll move to the next matching PR."
        case .behind where canUpdate:
            "GitHub will merge \(pull.base) into \(pull.head) and rerun any configured checks. This PR stays open."
        case .conflicts where canResolve:
            "Send the PR title, conflicting lines, file paths and nearby code to Codex. You’ll see both sides and the proposed edits before anything is pushed."
        case .behind, .conflicts:
            "The source branch is in another repository or is unavailable. Open GitHub to update the contributor’s branch."
        case .draft:
            "Couldn’t verify the draft status. Refresh the PR or check it on GitHub."
        case .blocked:
            "GitHub requires more before this PR can merge."
        case .checking:
            "GitHub is still calculating whether this PR can be merged. Refresh in a moment."
        case .closed:
            "This PR is no longer open. Refresh to update your queue."
        }
    }
}

struct PullActionButton: View {
    let state: Workspace
    @State private var latest: ActionRequest?
    @Binding var request: ActionRequest?
    @Environment(\.studio) private var studio

    var body: some View {
        if state.checkingStatus {
            pill("Checking…", icon: nil, tint: .secondary)
        } else if let target = state.mergeTarget {
            let report = latest?.target == target ? latest?.report : nil
            let title = target.state == .blocked ? report?.headline ?? target.action.title : target.action.title
            Button { request = ActionRequest(target: target, report: report) } label: {
                pill(title, icon: target.action.icon, tint: target.tint(studio))
            }
            .buttonStyle(.plain)
            .help("Review \(target.pull.repository) #\(target.pull.number) · \(title)")
            .disabled(!state.canAct(on: target))
            .task(id: target) {
                latest = nil
                guard target.state == .blocked || target.state == .unstable, let source = state.source else { return }
                let report = try? await state.client(source).readiness(for: target.pull, baseSHA: target.baseSHA,
                                                                     account: state.account)
                if !Task.isCancelled { latest = ActionRequest(target: target, report: report) }
            }
        } else {
            Button { state.refresh() } label: {
                pill("Refresh status", icon: "arrow.clockwise", tint: .primary)
            }
            .buttonStyle(.plain)
            .disabled(state.refreshing || state.applying)
        }
    }

    private func pill(_ title: String, icon: String?, tint: Color) -> some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).frame(width: 16).accessibilityHidden(true) }
            else { ProgressView().controlSize(.small).frame(width: 16) }
            Text(title)
        }
        .font(.body.weight(.semibold)).fixedSize()
        .foregroundStyle(tint).padding(.horizontal, 10)
        // Keep the adjacent paging controls stationary while status changes.
        .frame(minWidth: 154, minHeight: 28)
        .background(tint.opacity(0.12), in: Capsule())
        .contentShape(Rectangle())
    }
}

struct PullActionSheet: View {
    let state: Workspace
    let target: MergeTarget
    var report: ReviewReadiness?
    var readyOnly = false
    var refreshInbox: (() -> Void)?
    var didMarkReady: ((PullRequest) -> Void)?
    var stillCurrent: () -> Bool = { true }
    @State private var fetched: ReviewReadiness?
    @State private var checking = false
    @State private var cardHeight: CGFloat = 64
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studio) private var studio
    @State private var proposal: ConflictProposal?
    @State private var index = 0
    @State private var preparing: Task<Void, Never>?
    @State private var error: String?
    @State private var readyInstead = false

    private var pull: PullRequest { target.pull }
    private var markingReady: Bool { target.canMarkReady && (target.state == .draft || readyInstead || readyOnly) }
    private var targetsBase: Bool { markingReady || (target.state != .conflicts && target.state != .behind) }
    private var working: Bool { preparing != nil || state.applying }
    private var heading: String {
        if markingReady { return "Mark draft ready for review?" }
        if target.state == .blocked { return "What’s blocking this PR?" }
        return proposal == nil ? target.action.title : "Review resolution"
    }

    var body: some View {
        let warning = StudioAccent.orange.color(dark: studio.dark)
        VStack(alignment: .leading, spacing: studio.compact ? 12 : 16) {
            HStack(spacing: 10) {
                Image(systemName: markingReady ? "circle.dashed" : target.action.icon).imageScale(.large)
                    .foregroundStyle(markingReady ? studio.accent : target.tint(studio)).accessibilityHidden(true)
                Text(heading).font(.title2.bold())
                    .fixedSize().accessibilityAddTraits(.isHeader)
                Spacer()
                Text(verbatim: "@\(state.account)").foregroundStyle(.secondary).lineLimit(1)
                    .truncationMode(.middle).help(state.account)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: "\(pull.repository)  #\(pull.number)")
                    .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                Text(verbatim: pull.title).font(.title3.weight(.semibold)).lineLimit(2).help(pull.title)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if targetsBase {
                    branch("PR branch", pull.head, pull.headSHA)
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    branch(target.canSquash ? "Merge into" : "Base branch", pull.base, target.baseSHA)
                } else {
                    branch("Incoming base", pull.base, target.baseSHA)
                    Image(systemName: "arrow.right").foregroundStyle(.secondary)
                    branch("PR branch", pull.head, pull.headSHA)
                }
            }
            if let error {
                Label {
                    details(error).textSelection(.enabled)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(warning)
                }
            } else if let phase = state.writePhase {
                Text(verbatim: phase.help)
                    .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            } else if !stillCurrent() {
                details(Workspace.ActionError.stale.localizedDescription)
            } else if markingReady {
                details("GitHub will ask any code owners to review this PR. The PR will stay open without merging.")
                if target.state == .conflicts {
                    Label("Merge conflicts will remain.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(warning)
                }
            } else if let proposal {
                ConflictReview(edits: proposal.edits, index: $index)
                Text("Push a merge commit to the PR branch, including clean changes from the base. This PR stays open.")
                    .font(.callout).foregroundStyle(.secondary).lineLimit(2)
            } else {
                if target.state == .unstable {
                    Label("Some checks are pending or failing. Review the checks on GitHub before merging.",
                          systemImage: "exclamationmark.triangle.fill").foregroundStyle(warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if target.state == .blocked || target.state == .unstable {
                    ScrollView {
                        ReviewStatusCard(pull: pull, report: report ?? fetched, loading: checking)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                    }.frame(height: min(cardHeight, target.canSquash ? 150 : 246))
                }
                if target.state != .blocked { details(target.explanation) }
                if target.canResolve {
                    Label("Uses a temporary Git repository. Your local checkout stays untouched.", systemImage: "sparkles")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if target.canMarkReady && !working && state.canAct(on: target) {
                    Button("Mark draft ready for review…") { readyInstead = true }
                        .buttonStyle(.link)
                }
            }
            Divider()
            HStack(spacing: 10) {
                if let url = pull.url {
                    Link("Open on GitHub", destination: url).font(.callout).foregroundStyle(studio.accent)
                }
                if markingReady && !working && error == nil && state.canAct(on: target) && stillCurrent() {
                    IconButton(title: "Refresh status", systemImage: "arrow.clockwise", action: reload)
                        .help("Refresh status")
                }
                Spacer()
                if working {
                    ProgressView().controlSize(.small)
                    Text(state.writePhase?.label ?? "Preparing with Codex…")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Button(closeTitle) {
                    preparing?.cancel()
                    state.stopWaiting()
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                if !working {
                    primaryButton.buttonStyle(PrimaryActionStyle(accent: studio.accent, foreground: studio.onAccent))
                }
            }
        }
        .padding(studio.compact ? 18 : 22).frame(width: proposal == nil ? 540 : 760)
        .background(studio.canvas)
        .task {
            guard report == nil, target.state == .blocked || target.state == .unstable,
                  let source = state.source else { return }
            checking = true
            defer { checking = false }
            fetched = try? await state.client(source).readiness(for: pull, baseSHA: target.baseSHA, account: state.account)
        }
        .onDisappear {
            preparing?.cancel()
            if state.mergeTarget == target { state.stopWaiting() }
        }
    }

    private func details(_ message: String) -> some View {
        let maxHeight: CGFloat = 114
        let text = Text(verbatim: message).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        return ViewThatFits(in: .vertical) {
            text
            ScrollView { text }.frame(height: maxHeight)
        }.frame(maxHeight: maxHeight).fixedSize(horizontal: false, vertical: true)
    }

    private var closeTitle: String {
        if let phase = state.writePhase { return phase == .verifying ? "Cancel" : "Stop waiting" }
        if error != nil { return "Close" }
        return proposal == nil ? "Cancel" : "Discard"
    }

    private func branch(_ label: String, _ name: String, _ sha: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label).font(.caption.weight(.medium))
                Spacer()
                Text(String(sha.prefix(8))).font(.system(.caption, design: .monospaced)).help(sha)
            }.foregroundStyle(.secondary)
            Text(verbatim: name).font(.system(.body, design: .monospaced)).lineLimit(1)
                .truncationMode(.middle).help(name).textSelection(.enabled)
        }
        .padding(studio.compact ? 9 : 12).studioPanel(cornerRadius: 12)
    }

    @ViewBuilder private var primaryButton: some View {
        if error != nil || !state.canAct(on: target) || !stillCurrent() {
            refresh
        } else if markingReady {
            Button("Mark ready for review") { apply(.markReady) }
        } else if let proposal {
            if index + 1 < proposal.edits.count {
                Button("Review next") { index += 1 }
            } else {
                Button("Push resolution") { apply(.publish(proposal)) }
            }
        } else if target.canResolve {
            Button("Resolve with Codex", action: prepare)
        } else if target.canUpdate {
            Button("Update branch") { apply(.update) }
        } else if target.canSquash {
            Button("Confirm squash & merge") { apply(.squash) }
        } else {
            refresh
        }
    }

    private var refresh: some View {
        Button("Refresh", action: reload)
    }

    private func reload() {
        dismiss()
        if let refreshInbox { refreshInbox() } else { state.refresh() }
    }

    private func prepare() {
        guard !working, state.canAct(on: target), let source = state.source else { return }
        preparing = Task {
            defer { preparing = nil }
            do {
                let result = try await ConflictProposal(target: target, source: source, account: state.account,
                                                        runner: state.runner)
                try Task.checkCancellation()
                guard state.canAct(on: target) else { throw Workspace.ActionError.stale }
                proposal = result
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    private func apply(_ change: Workspace.Change) {
        guard !working, stillCurrent() else { return }
        state.apply(change, to: target) { result in
            switch result {
            case .success:
                if case .markReady = change, let open = state.selected { didMarkReady?(open) }
                dismiss()
            case .failure(let error):
                proposal = nil
                self.error = error.localizedDescription
            }
        }
    }
}

private extension WritePhase {
    var label: String {
        switch self {
        case .verifying: "Checking PR…"
        case .submitting: "Updating GitHub…"
        case .confirming: "Checking result…"
        }
    }

    var help: String {
        switch self {
        case .verifying: "Checking your account, branches and revisions. You can still cancel before sending the change."
        case .submitting: "If you stop waiting, GitHub may still complete this change. Refresh the PR before trying again."
        case .confirming: "Checking the result on GitHub. This won’t submit the change again."
        }
    }
}
