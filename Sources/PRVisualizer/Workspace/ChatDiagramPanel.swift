import PRCore
import SwiftUI

extension Workspace {
    var chatDisclosure: String {
        let images = harness == .codex ? " You choose whether to resend earlier screenshots." : ""
        return "Visualize chat sends this thread’s title, all completed questions, answers and cited paths to \(harness.name). It skips unsent drafts and attaches no PR patches." + images
    }
}

struct VisualizeChatButton: View {
    let workspace: Workspace
    let accent: Color
    @State private var panel: NSPanel?

    var body: some View {
        let chat = workspace.questions
        Button(action: show) {
            Label(chat.picture == nil ? "Visualize chat" : "Chat diagram", systemImage: "point.3.connected.trianglepath.dotted")
                .font(.callout.weight(.semibold)).foregroundStyle(accent)
                .padding(.horizontal, 10).frame(height: 27)
                .background(accent.opacity(0.11), in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain).fixedSize().keyboardShortcut("g", modifiers: [.option, .command])
        .disabled(chat.asking && chat.picture == nil)
        .help(chat.picture == nil ? workspace.chatDisclosure : "Reopen this thread’s diagram (⌥⌘G)")
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { event in
            guard let panel, event.object as? NSPanel === panel else { return }
            chat.cancelPicture()
            self.panel = nil
        }
        .onDisappear { panel?.close() }
    }

    private func show() {
        if let panel { panel.makeKeyAndOrderFront(nil); return }
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 880, height: 610),
                             styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Chat diagram"
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        window.hidesOnDeactivate = false
        window.worksWhenModal = true
        window.contentViewController = NSHostingController(rootView: ChatDiagramPanel(workspace: workspace))
        window.contentMinSize = NSSize(width: 550, height: 360)
        window.setContentSize(NSSize(width: 960, height: 710))
        if let owner = NSApp.keyWindow, let screen = owner.screen,
           screen.visibleFrame.maxX - owner.frame.maxX > window.frame.width + 12 {
            window.setFrameTopLeftPoint(NSPoint(x: owner.frame.maxX + 12, y: owner.frame.maxY))
        } else { window.center() }
        panel = window
        window.makeKeyAndOrderFront(nil)
        let chat = workspace.questions
        if chat.picture == nil, chat.chatRequest?.images.isEmpty == true { chat.visualizeChat(in: workspace) }
    }
}

private struct ChatDiagramPanel: View {
    let workspace: Workspace
    @Environment(\.colorScheme) private var scheme
    private var chat: DiagramQuestions { workspace.questions }
    private var images: Int { chat.chatRequest?.images.count ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    let title = chat.picture?.exploration.active?.prompt ?? chat.selection?.text ?? ""
                    Text(verbatim: title).font(.headline).lineLimit(1).truncationMode(.middle).help(title)
                    Text(status).font(.callout).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if chat.drawing {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { chat.cancelPicture() }
                } else if chat.picture != nil {
                    generateButton
                }
            }
            .padding(.horizontal, 18).frame(height: 62)
            Divider()
            if let error = chat.pictureError {
                Label(error, systemImage: "exclamationmark.triangle").padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading).background(.orange.opacity(0.1))
            }
            if let picture = chat.picture {
                ChatPictureView(picture: picture, turns: chat.turns)
                    .id(picture.id)
                Divider()
                ChatExampleBar(workspace: workspace, view: picture.exploration)
                    .id(picture.id)
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "point.3.connected.trianglepath.dotted").font(.system(size: 36))
                        .foregroundStyle(workspace.mode.accent(in: scheme))
                    Text(chat.drawing ? "Drawing your conversation…" : "Visualize this conversation")
                        .font(.title2.bold())
                    Text(workspace.chatDisclosure).foregroundStyle(.secondary).frame(maxWidth: 390)
                    if !chat.drawing { generateButton.controlSize(.large) }
                }
                .multilineTextAlignment(.center).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .tint(workspace.mode.accent(in: scheme))
    }

    private var status: String {
        let covered = chat.picture?.replyCount ?? chat.turns.count
        let extra = chat.turns.count - covered
        let count = covered == 1 ? "1 reply" : "\(covered) replies"
        let included = chat.picture?.imageCount ?? 0
        return "\(workspace.harness.name) · \(count)" + (included > 0 ? " · \(included) \(included == 1 ? "image" : "images")" : "")
            + (extra > 0 ? " · \(extra) new" : "")
    }

    private var generateButton: some View {
        let label = chat.picture == nil ? "Generate diagram" : "Refresh diagram"
        return Group {
            if images > 0 {
                Menu(label) {
                    Button("Text and citations only") { chat.visualizeChat(in: workspace) }
                    if images <= ChatImage.limit {
                        Button("Also send previously shared screenshots (\(images))") {
                            chat.visualizeChat(in: workspace, includeImages: true)
                        }
                    } else {
                        Text("Codex supports up to \(ChatImage.limit) images per request")
                    }
                }
            } else {
                Button(label, systemImage: "arrow.clockwise") { chat.visualizeChat(in: workspace) }
            }
        }
        .fixedSize().disabled(chat.asking || chat.picture?.exploration.working == true).help(workspace.chatDisclosure)
    }
}
