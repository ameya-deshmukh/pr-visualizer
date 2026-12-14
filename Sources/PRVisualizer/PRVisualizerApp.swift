import PRCore
import SwiftUI

@main
struct PRVisualizerApp: App {
    @State private var state = Workspace()
    @State private var managing = false
    @AppStorage("sidebarOnRight") private var onRight = false
    @AppStorage("sidebarHidden") private var hidden = false

    var body: some Scene {
        Window("PR Visualizer", id: "workspace") {
            HStack(spacing: 0) {
                if !hidden && !onRight { sidebar; Divider() }
                Group {
                    if let pull = state.selected {
                        Review(state: state, pull: pull).id(pull.id)
                    } else if state.refreshing {
                        ProgressView("Fetching open pull requests…")
                    } else {
                        ContentUnavailableView {
                            Label(state.repositories.isEmpty ? "Choose a repository" : "No open pull requests",
                                  systemImage: "tray")
                        } description: {
                            if let error = state.inboxError { Text(error).lineLimit(3) }
                        } actions: {
                            Button("Manage repositories") { managing = true }.buttonStyle(.borderedProminent)
                            if !state.repositories.isEmpty { Button("Refresh") { state.refresh() } }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .controlBackgroundColor))
                if !hidden && onRight { Divider(); sidebar }
            }
            .frame(minWidth: 960, minHeight: 620)
            .tint(state.mode == .sketchbook ? SketchInk.after.accent : .indigo)
            .sheet(isPresented: $managing) { Connections(state: state).tint(.indigo) }
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    Button("Toggle sidebar", systemImage: onRight ? "sidebar.right" : "sidebar.left") {
                        hidden.toggle()
                    }.help("Toggle sidebar (⌃⌘S)")
                    Menu("Layout", systemImage: "rectangle.split.2x1") {
                        layout
                    }.help("Sidebar position")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(state.isSample ? "Connect GitHub" : "Repositories", systemImage: "folder.badge.gearshape") {
                        managing = true
                    }
                    .help(state.isSample ? "Connect GitHub" : "Manage repositories")
                }
            }
            .onChange(of: onRight) { hidden = false }
            .task {
                await SketchFonts.load()
                if !Task.isCancelled { state.refresh() }
            }
            .onDisappear { state.stop() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                state.stop()
            }
        }
        .defaultSize(width: 1160, height: 735)
        .commands {
            CommandGroup(after: .sidebar) {
                layout
                Button(hidden ? "Show Sidebar" : "Hide Sidebar") { hidden.toggle() }
                    .keyboardShortcut("s", modifiers: [.control, .command])
            }
            CommandGroup(after: .newItem) {
                Button("Refresh Pull Requests") { state.refresh() }.keyboardShortcut("r").disabled(state.isSample)
                Button("Manage GitHub…") { managing = true }.keyboardShortcut(",")
            }
        }
    }

    private var sidebar: some View {
        Inbox(state: state) { managing = true }
            .padding(.top, 18).frame(width: 275).background(.regularMaterial)
    }

    private var layout: some View {
        Picker("Sidebar Position", selection: $onRight) {
            Text("Left").tag(false)
            Text("Right").tag(true)
        }
        .pickerStyle(.inline)
    }
}
