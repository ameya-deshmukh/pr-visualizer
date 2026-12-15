import PRCore
import SwiftUI

extension RepositoryMap.Origin {
    var label: String {
        switch self {
        case .repository: "Repository map"
        case .partialTree: "Partial repository map"
        case .changes: "PR files only"
        case .sample: "Sample map"
        }
    }
}

extension RepositoryMap {
    func focus(_ component: Component, with path: String) -> DiagramSelection {
        let group = planes.first { $0.components.contains(component) }?.name ?? ""
        return DiagramSelection(text: "\(component.name) · \(path)", context: """
        Repository map: \(group) / \(component.name). No scenario has been generated.
        The reviewer chose \(path) for context. The label is inferred from filenames.
        A connection between the component and patch is uncertain unless supported by the code.
        """, files: [path])
    }
}

struct EaglePreview: View {
    let state: Workspace
    let scroll: ScrollViewProxy
    @Binding var showingExample: Bool
    @State private var selected: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button("Play sample run", systemImage: "play.rectangle") { showingExample = true }
                if state.repositoryMap == nil {
                    Button("Build repository map", action: state.rebuildMap)
                }
                Text("No model call").font(.caption).foregroundStyle(.secondary)
            }
            if let map = state.repositoryMap {
                HStack(spacing: 10) {
                    Text(map.origin.label).font(.headline).fixedSize()
                    Spacer()
                    if let selected, map.components.indices.contains(selected) {
                        let asset = map.components[selected]
                        let plane = map.planes.first { $0.components.contains(asset) }
                        Text("\(plane?.name ?? "")  ›  \(asset.name)").font(.callout.weight(.medium))
                            .lineLimit(1).truncationMode(.middle).help(asset.name)
                        Menu("Ask with patch…", systemImage: "bubble.left") {
                            Text("Choose a changed file for context")
                            ForEach(state.files, id: \.path) { file in
                                Button(file.path) { state.questions.select(map.focus(asset, with: file.path)) }
                            }
                        }
                        .fixedSize().help("Choose one patch and draft a question about \(asset.name)")
                    } else {
                        Text("Pick a component to ask about it").font(.callout).foregroundStyle(.secondary)
                    }
                }
                .frame(height: 28)
                EagleBoard(map: map, trail: [], ink: .start, progress: 1, inspected: selected) { node in
                    if selected != node { state.questions.select(nil) }
                    selected = node
                }
                .padding(14).background(SketchInk.paper, in: .rect(cornerRadius: 12))
                .environment(\.colorScheme, .light)
                .onChange(of: state.questions.selection) { revealSelection() }
                .onChange(of: state.questions.asking) { if state.questions.asking { revealSelection() } }
                if map.origin == .changes {
                    Text("The repository tree was unavailable. This map only covers this PR. Check GitHub Contents access and rebuild from Map.").foregroundStyle(.orange)
                }
            }
            Text("The map uses default-branch filenames and stays in place until you rebuild it. Pick a component and choose a patch for a question, or use Visualize to send the group and component names with this PR. During playback, Point & ask uses the files cited by the scenario.")
                .foregroundStyle(.secondary).lineSpacing(2)
        }
    }

    private func revealSelection() {
        if let selected, state.questions.selection != nil {
            scroll.scrollTo(EagleTarget.component(selected), anchor: .center)
        }
    }
}
