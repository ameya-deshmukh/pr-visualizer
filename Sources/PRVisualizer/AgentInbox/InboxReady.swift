import PRCore
import SwiftUI

extension AgentSession {
    func canPrepare(_ item: InboxItem, in workspace: Workspace) -> Bool {
        item.pull.isDraft && !item.stale && item.facts != nil && current?.evidenceKey == item.evidenceKey &&
        current?.pull == item.pull && current?.stale == false && source != nil && source == workspace.source &&
        account == workspace.account && workspace.repositories.contains(item.pull.repository) &&
        !workspace.applying && (retryAfter ?? .distantPast) <= .now &&
        queue.marks[item.revision] != .sending && queue.marks[item.revision] != .uncertain
    }

    func prepare(_ item: InboxItem, in workspace: Workspace) async throws -> MergeTarget {
        guard canPrepare(item, in: workspace), let client else { throw Workspace.ActionError.stale }
        let target = try await client.mergeTarget(for: item.pull)
        try Task.checkCancellation()
        guard canPrepare(item, in: workspace), target.canMarkReady,
              target.baseSHA == item.facts?.baseSHA else { throw Workspace.ActionError.stale }
        return target
    }
}

struct InboxReady: View {
    let session: AgentSession
    let item: InboxItem
    let workspace: Workspace
    @State private var preview: (Workspace, MergeTarget)?
    @State private var failure: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let (model, target) = preview {
                PullActionSheet(state: model, target: target, readyOnly: true, refreshInbox: session.refresh,
                                didMarkReady: { open in
                                    guard workspace.account == model.account, workspace.source == model.source,
                                          workspace.repositories.contains(item.pull.repository) else { return }
                                    workspace.reflectReady(open)
                                    session.queue.reflectReady(open)
                                    session.refresh()
                                },
                                stillCurrent: { session.canPrepare(item, in: workspace) })
                    .onDisappear {
                        model.stopWaiting()
                        guard workspace.account == model.account, workspace.source == model.source,
                              workspace.repositories.contains(item.pull.repository) else { return }
                        if model.unconfirmedPull != nil { workspace.unconfirmedPull = item.pull }
                    }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Mark draft ready for review?").font(.title2.bold())
                    Text(verbatim: "\(item.pull.repository) #\(item.pull.number)").foregroundStyle(.secondary)
                    if let failure { Text(verbatim: failure).fixedSize(horizontal: false, vertical: true) }
                    else { ProgressView("Checking this revision…").controlSize(.small) }
                    HStack {
                        if let url = item.pull.url { Link("Open on GitHub", destination: url) }
                        Spacer()
                        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                        if failure != nil { Button("Refresh") { session.refresh(); dismiss() } }
                    }
                }.padding(24).frame(width: 480)
            }
        }
        .task {
            do {
                let target = try await session.prepare(item, in: workspace)
                preview = (Workspace(confirmation: target, from: workspace), target)
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }
}
