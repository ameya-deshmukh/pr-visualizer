import PRCore
import SwiftUI

@main
struct PRVisualizerApp: App {
    @State private var state = Workspace()
    @State private var session: AgentSession?
    @State private var showingInbox = false
    @State private var returnToInbox = false
    @State private var managing = false
    @State private var styling = false
    @State private var diagramHistory = false
    @State private var guide: GuidePage?
    @State private var action: ActionRequest?
    @AppStorage("sidebarOnRight") private var onRight = false
    @AppStorage("sidebarHidden") private var hidden = false
    @State private var width: CGFloat = 960
    private var panes = PanePreferences()
    @State private var sidebarPopover = false

    private var floatingSidebar: Bool {
        !showingInbox && (state.expandedPane != nil || (state.tutor.presented && width < 1260))
    }

    var body: some Scene {
        Window("superagent", id: "workspace") {
            HStack(spacing: 0) {
                if !showingInbox && !hidden && !onRight && !floatingSidebar { sidebar; Divider() }
                Group {
                    if showingInbox, let session {
                        AgentInboxView(session: session, workspace: state, back: toggleInbox) { pull, mode in
                            guard state.openFromInbox(pull, mode: mode) else { return }
                            returnToInbox = true
                            showingInbox = false
                        }.id(ObjectIdentifier(session))
                    } else if let pull = state.selected {
                        Review(state: state, pull: pull).id(pull.id)
                    } else if state.refreshing {
                        ProgressView("Fetching open pull requests…")
                    } else {
                        ContentUnavailableView {
                            Label(!state.filter.isEmpty ? "No matching PRs" : state.repositories.isEmpty ? "Choose a repository" : "No open pull requests",
                                  systemImage: "tray")
                        } description: {
                            if let error = state.inboxError { Text(error).lineLimit(3) }
                        } actions: {
                            if !state.filter.isEmpty { Button("Clear filter") { state.filter = "" } }
                            Button("Manage repositories") { managing = true }.buttonStyle(.borderedProminent)
                            if !state.repositories.isEmpty { Button("Refresh") { state.refresh() } }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(StudioBackdrop())
                if !showingInbox && !hidden && onRight && !floatingSidebar { Divider(); sidebar }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onChange(of: floatingSidebar) { sidebarPopover = false }
            .background(InboxKeys { event, editing in
                guard returnToInbox, !showingInbox, !editing, state.expandedPane == nil,
                      state.questions.selection == nil, !state.tutor.presented,
                      event.keyCode == 53, !event.isARepeat else { return false }
                toggleInbox()
                return true
            })
            .safeAreaInset(edge: .top, spacing: 0) {
                if let pull = state.unconfirmedPull {
                    HStack {
                        Label("Change unconfirmed for #\(pull.number). GitHub may still finish it.",
                              systemImage: "exclamationmark.triangle.fill")
                        Spacer()
                        if let url = pull.url { Link("Open on GitHub", destination: url) }
                        Button("Refresh") { state.refresh() }.disabled(state.refreshing)
                        IconButton(title: "Dismiss", systemImage: "xmark") { state.unconfirmedPull = nil }
                    }
                    .font(.callout.weight(.medium)).padding(.vertical, 4).padding(.leading, 18).padding(.trailing, 10)
                    .background(.orange.opacity(0.12))
                } else if let notice = state.actionNotice {
                    HStack {
                        Label(notice, systemImage: "checkmark.circle.fill").lineLimit(2)
                        Spacer()
                        IconButton(title: "Dismiss", systemImage: "xmark") { state.actionNotice = nil }
                            .help("Dismiss")
                    }
                    .font(.callout.weight(.medium)).padding(.vertical, 4).padding(.leading, 18).padding(.trailing, 10)
                    .background(.green.opacity(0.12))
                    .task(id: notice) {
                        try? await Task.sleep(for: .seconds(7))
                        if !Task.isCancelled, state.actionNotice == notice { state.actionNotice = nil }
                    }
                }
            }
            .frame(minWidth: 960, minHeight: 620)
            .overlay { ResizeCursors.windowFrame.ignoresSafeArea().allowsHitTesting(false) }
            .sheet(isPresented: $managing) { Connections(state: state) }
            .sheet(isPresented: $diagramHistory) { DiagramLibrary(workspace: state) }
            .sheet(item: $guide) { page in Guide(page: page) }
            .sheet(item: $action) { request in
                PullActionSheet(state: state, target: request.target, report: request.report)
            }
            .toolbar {
                ToolbarItemGroup(placement: .navigation) {
                    if !showingInbox {
                        Button("Toggle sidebar", systemImage: onRight ? "sidebar.right" : "sidebar.left",
                               action: toggleSidebar)
                            .help("Toggle sidebar (⌃⌘S)")
                            .popover(isPresented: $sidebarPopover) {
                                Inbox(state: state, floating: true) { managing = true }
                            }
                    }
                    Button(action: toggleInbox) {
                        Label(showingInbox ? "Visualizer" : "Agent Inbox", systemImage: showingInbox ? "chevron.left" : "tray.full")
                            .labelStyle(.titleAndIcon)
                    }.help("Toggle Agent Inbox (⌘I)").disabled(state.applying || session?.preview != nil)
                }
                if !showingInbox, !state.isSample, state.selected != nil {
                    ToolbarItem(placement: .primaryAction) {
                        QueueControls(state: state, request: $action)
                    }
                    #if compiler(>=6.2)
                    if #available(macOS 26, *) {
                        ToolbarSpacer(.fixed, placement: .primaryAction)
                    }
                    #endif
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Appearance", systemImage: "paintpalette") { styling.toggle() }
                        .help("Appearance and layout (⌥⌘,)")
                        .disabled(state.applying || session?.preview != nil)
                        .popover(isPresented: $styling, arrowEdge: .bottom) { AppearanceOptions() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Setup and examples", systemImage: "questionmark.circle") { guide = .setup }
                        .help("Check setup, try sample PRs and view shortcuts")
                        .disabled(session?.preview != nil)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(state.isSample ? "Connect GitHub" : "Repositories", systemImage: "folder.badge.gearshape") {
                        managing = true
                    }
                    .help(state.isSample ? "Connect GitHub" : "Manage repositories").disabled(session?.preview != nil)
                }
            }
            .modifier(StudioScope())
            .onChange(of: onRight) { hidden = false }
            .onChange(of: [state.source?.rawValue ?? "", state.account] + state.repositories) {
                session?.stop()
                returnToInbox = false
                session = showingInbox ? AgentSession(workspace: state) : nil
            }
            .task {
                await SketchFonts.load()
                if !Task.isCancelled { state.refresh() }
            }
            .onDisappear { session?.stop(); state.stop() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                session?.stop()
                state.stop()
            }
        }
        .defaultSize(width: 1160, height: 735)
        .commands {
            CommandGroup(replacing: .help) {
                Button("Setup and Diagnostics…") { guide = .setup }
                Button("Explore Sample PRs…") { guide = .examples }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Keyboard Shortcuts…") { guide = .shortcuts }
                Divider()
                Link("User Guide", destination: ProjectLinks.guide)
                Link("Release Notes", destination: ProjectLinks.releases)
            }
            CommandGroup(after: .sidebar) {
                Button("Appearance…") { styling.toggle() }.keyboardShortcut(",", modifiers: [.option, .command])
                    .disabled(state.applying || session?.preview != nil)
                Button(showingInbox ? "Back to Visualizer" : "Agent Inbox", action: toggleInbox)
                    .keyboardShortcut("i").disabled(state.applying || session?.preview != nil)
                layout
                Button("Reset Pane Sizes") {
                    panes.reset()
                    state.expandedPane = nil
                }
                Button(floatingSidebar ? "Show Pull Requests" : hidden ? "Show Sidebar" : "Hide Sidebar",
                       action: toggleSidebar)
                    .keyboardShortcut("s", modifiers: [.control, .command]).disabled(showingInbox)
            }
            CommandGroup(after: .newItem) {
                Button("Previous Pull Request") { state.moveSelection(by: -1) }
                    .keyboardShortcut("[").disabled(showingInbox || !state.canMove(by: -1))
                Button("Next Pull Request") { state.moveSelection(by: 1) }
                    .keyboardShortcut("]").disabled(showingInbox || !state.canMove(by: 1))
                Divider()
                Button("Refresh Pull Requests") {
                    if showingInbox { session?.refresh() } else { state.refresh() }
                }.keyboardShortcut("r").disabled(state.isSample)
                Button("Diagram History…") { diagramHistory = true }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(!state.historyAvailable || state.applying || session?.preview != nil)
                Button("Manage GitHub…") { managing = true }.keyboardShortcut(",")
                    .disabled(session?.preview != nil)
            }
        }
    }

    private func toggleSidebar() {
        if floatingSidebar { sidebarPopover.toggle() }
        else { hidden.toggle() }
    }

    private func toggleInbox() {
        guard !state.applying, session?.preview == nil, NSApp.keyWindow?.sheetParent == nil,
              NSApp.keyWindow?.attachedSheet == nil else { return }
        if session == nil { session = AgentSession(workspace: state) }
        showingInbox.toggle()
        returnToInbox = false
    }

    private var sidebar: some View {
        let size = PaneSize(panes.pulls, automatic: 275, minimum: 238,
                            maximum: width - (state.tutor.presented ? 960 : 685))
        return Inbox(state: state) { managing = true }
            .sidebarSize(size, preferred: panes.$pulls, onRight: onRight)
    }

    private var layout: some View {
        Picker("Sidebar Position", selection: $onRight) {
            Text("Left").tag(false)
            Text("Right").tag(true)
        }
        .pickerStyle(.inline)
    }
}
