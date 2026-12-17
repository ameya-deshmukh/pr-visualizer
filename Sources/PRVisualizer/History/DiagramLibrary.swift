import PRCore
import SwiftUI

struct DiagramHistoryButton: View {
    let workspace: Workspace
    var chat = false
    @Environment(\.studio) private var studio
    @State private var showing = false

    var body: some View {
        if let scope = workspace.diagramScope {
            let issue = workspace.diagrams.failures[scope]
            Button { showing = true } label: {
                ViewThatFits(in: .horizontal) {
                    if !chat && workspace.mode != .eagle {
                        Label("History", systemImage: "clock.arrow.circlepath").fixedSize()
                    }
                    Image(systemName: "clock.arrow.circlepath").frame(width: 28)
                }
                .font(.callout.weight(.semibold)).frame(height: 28).contentShape(Rectangle())
                .foregroundStyle(studio.accent)
                .overlay(alignment: .topTrailing) {
                    if issue != nil { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange) }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Diagram history")
            .help(issue ?? "Save or open a diagram on this Mac")
            .sheet(isPresented: $showing) { DiagramLibrary(workspace: workspace, chat: chat) }
        }
    }
}

struct DiagramLibrary: View {
    let workspace: Workspace
    var chat = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.studio) private var studio
    @State private var scopes: [DiagramScope] = []
    @State private var selected: DiagramScope?
    @State private var loaded = false
    @State private var error: String?

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Label("Diagram history", systemImage: "clock.arrow.circlepath")
                    .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                if !scopes.isEmpty {
                    Picker("Pull request", selection: $selected) {
                        ForEach(scopes, id: \.self) { scope in
                            Text(verbatim: "\(scope.repository) #\(scope.number)").tag(Optional(scope))
                        }
                    }.labelsHidden().frame(maxWidth: 364, alignment: .leading)
                }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Divider()
            if let selected, workspace.historyAvailable {
                DiagramTimeline(scope: selected, workspace: workspace, chat: chat)
                    .id(selected)
            } else if !loaded {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView("No saved diagrams", systemImage: "photo.on.rectangle",
                    description: Text("Open a PR and choose History to save a diagram on this Mac."))
            }
            if let error { Text(error).foregroundStyle(.secondary) }
        }
        .padding(20).frame(width: 830, height: 510)
        .background(studio.canvas)
        .onChange(of: [workspace.account] + workspace.repositories) { dismiss() }
        .onChange(of: workspace.historyAvailable) { dismiss() }
        .task {
            let active = workspace.diagramScope
            do {
                scopes = try await workspace.diagrams.archive.pulls(account: workspace.account, repositories: workspace.repositories)
            } catch { self.error = error.localizedDescription }
            if let active, !scopes.contains(active) { scopes.insert(active, at: 0) }
            selected = active ?? scopes.first
            loaded = true
        }
    }
}
