import PRCore
import SwiftUI

struct DiagramEditBar: View {
    @Bindable var workspace: Workspace
    let visual: VisualResult
    let editing: FocusState<Bool>.Binding
    @Environment(\.studio) private var studio
    @State private var showingInfo = false

    private var disclosure: String {
        let map = workspace.mode == .eagle ? ", map component names" : ""
        return "Update diagram sends your request, the current diagram\(map), PR title, description, file names and patch excerpts to \(workspace.harness.name). Chat, screenshots and tutor answers stay out of this request."
    }

    var body: some View {
        let valid = DiagramEdit(request: workspace.diagramRequest, current: visual) != nil
        HStack(spacing: 8) {
            if workspace.revising {
                ProgressView().controlSize(.small)
                Text("Updating diagram with \(workspace.harness.name)…").fontWeight(.medium)
                Spacer()
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "pencil").foregroundStyle(studio.accent).accessibilityHidden(true)
                    TextField("Give me a concrete example…", text: $workspace.diagramRequest)
                        .textFieldStyle(.plain).focused(editing)
                        .accessibilityLabel("Describe a change to the diagram")
                        .onSubmit(workspace.reviseDiagram)
                    if !valid && !workspace.diagramRequest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("One line, up to \(DiagramEdit.limit) characters")
                            .font(.caption).foregroundStyle(StudioAccent.orange.color(dark: studio.dark)).fixedSize()
                    }
                }
                .padding(.horizontal, 11).frame(height: 31)
                .studioPanel(cornerRadius: 11)
                .overlay {
                    if editing.wrappedValue {
                        RoundedRectangle(cornerRadius: 11).strokeBorder(studio.accent, lineWidth: 1.5)
                            .allowsHitTesting(false)
                    }
                }
                if workspace.canUndoDiagramEdit {
                    IconButton(title: "Undo diagram edit", systemImage: "arrow.uturn.backward", action: workspace.undoDiagramEdit)
                        .help("Restore the previous diagram without sending another request")
                }
                IconButton(title: "What gets sent", systemImage: "info.circle") { showingInfo.toggle() }
                    .foregroundStyle(.secondary).help(disclosure)
                    .popover(isPresented: $showingInfo) { Text(disclosure).frame(width: 310).padding() }
                Button(action: workspace.reviseDiagram) {
                    Label("Update diagram", systemImage: "wand.and.stars")
                        .fontWeight(.semibold).foregroundStyle(valid ? studio.onAccent : studio.accent)
                        .padding(.horizontal, 12).frame(height: 31)
                        .background(studio.accent.opacity(valid ? 1 : 0.10), in: .rect(cornerRadius: 11))
                        .contentShape(Rectangle())
                }
                .keyboardShortcut(editing.wrappedValue ? KeyboardShortcut(.return, modifiers: .command) : nil)
                .buttonStyle(.plain).fixedSize().disabled(!valid).help(disclosure)
            }
        }
        .padding(.horizontal, studio.compact ? 7 : 10)
        .frame(maxHeight: .infinity)
        .background(studio.canvas)
        .overlay(alignment: .top) { Divider() }
    }
}
