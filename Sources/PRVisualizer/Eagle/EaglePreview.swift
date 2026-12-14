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

struct EaglePreview: View {
    let state: Workspace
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
                HStack {
                    Text(map.origin.label).font(.headline)
                    Spacer()
                    if let selected, map.components.indices.contains(selected) {
                        let asset = map.components[selected]
                        let plane = map.planes.first { $0.components.contains(asset) }
                        Text("\(plane?.name ?? "")  ›  \(asset.name)").font(.callout.weight(.medium))
                    } else {
                        Text("\(map.planes.count) groups · \(map.components.count) components").font(.callout)
                    }
                }
                EagleBoard(map: map, trail: [], ink: .after, progress: 1) { selected = $0 }
                    .padding(14).background(SketchInk.paper, in: .rect(cornerRadius: 12))
                    .environment(\.colorScheme, .light)
                if map.origin == .changes {
                    Text("The repository tree was unavailable. This map only covers this PR. Check GitHub Contents access and rebuild from Map.").foregroundStyle(.orange)
                }
            }
            Text("The app builds a reusable map locally from default-branch filenames. Visualize includes the group and component names in your request. Rebuild the map from the Map menu when the system changes.")
                .foregroundStyle(.secondary).lineSpacing(2)
        }
    }
}
