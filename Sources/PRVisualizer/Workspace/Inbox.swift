import PRCore
import SwiftUI

struct Inbox: View {
    @Bindable var state: Workspace
    var floating = false
    let manage: () -> Void
    var reader = ReaderSize(name: "pull requests", width: 375, height: 490)
    @State private var scrollTarget: PullRequest.ID?
    @FocusState private var searching: Bool
    @Environment(\.studio) private var studio

    private var emptyMessage: String {
        if !state.filter.isEmpty { return "No matching PRs" }
        if state.refreshing { return "Refreshing…" }
        return state.repositories.isEmpty ? "No repositories selected" : "No open pull requests"
    }

    var body: some View {
        let visible = state.visiblePulls
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.pull").font(.title3.weight(.medium))
                    .foregroundStyle(studio.accent).accessibilityHidden(true)
                Text("Pull requests").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Text("\(visible.count)").font(.body.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                if floating { reader.controls }
                if state.refreshing {
                    ProgressView().controlSize(.small).frame(width: 28, height: 28)
                } else if !state.isSample {
                    IconButton(title: "Refresh", systemImage: "arrow.clockwise") { state.refresh() }
                        .foregroundStyle(.secondary).help("Refresh pull requests (⌘R)")
                }
            }.frame(minHeight: 28).padding(.horizontal, 18).padding(.top, studio.compact ? 10 : 16)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                TextField("Search pull requests", text: $state.filter)
                    .textFieldStyle(.plain).focused($searching).foregroundStyle(.primary)
                    .onSubmit { searching = false }
                    .onExitCommand { searching = false }
                if !state.filter.isEmpty {
                    IconButton(title: "Clear", systemImage: "xmark.circle.fill", size: 24) { state.filter = "" }
                        .help("Clear filter")
                } else {
                    Text("⌘F").font(.caption).foregroundStyle(studio.accent).frame(width: 24, height: 24)
                }
            }
            .foregroundStyle(.secondary).padding(.leading, 12).padding(.trailing, 8)
            .frame(height: studio.compact ? 32 : 36)
            .studioGlass(cornerRadius: 14)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(searching ? studio.accent : .clear, lineWidth: 1.5))
            .padding(.horizontal, 12).padding(.vertical, studio.compact ? 8 : 12)
            .background {
                Button("Filter pull requests") { searching = true }
                    .keyboardShortcut("f").opacity(0).accessibilityHidden(true)
            }
            if let error = state.inboxError {
                ScrollView {
                    Text(error).font(.callout).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                .frame(maxHeight: 86)
                .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 14).padding(.bottom, 12)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if visible.isEmpty {
                        Text(emptyMessage)
                            .foregroundStyle(.secondary).padding(.horizontal, 8)
                    }
                    ForEach(visible) { pull in
                        WorkspaceRow(pull: pull, active: state.selected?.id == pull.id) {
                            searching = false
                            if state.selected?.id != pull.id { state.select(pull) }
                        }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 10).padding(.bottom, 8)
            }
            .scrollPosition(id: $scrollTarget)
            .onChange(of: state.selected?.id, initial: true) { _, id in scrollTarget = id }
            Divider().padding(.horizontal, 16)
            if state.isSample {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Sample workspace", systemImage: "square.stack.3d.up")
                        .font(.callout.weight(.medium)).foregroundStyle(.secondary)
                    Button(action: manage) {
                        HStack {
                            Label("Connect GitHub", systemImage: "link")
                            Spacer()
                            Image(systemName: "chevron.right").imageScale(.small)
                        }
                        .padding(.horizontal, 13).frame(height: 36)
                        .foregroundStyle(studio.accent).font(.body.weight(.semibold))
                        .studioGlass(cornerRadius: 14, interactive: true)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help("Connect to explore your own pull requests.")
                }.padding(16)
            } else {
                Button(action: manage) {
                    HStack(spacing: 10) {
                        AsyncImage(url: state.avatarURL) { image in
                            image.renderingMode(.original).resizable().scaledToFill()
                        } placeholder: {
                            Image(systemName: "person.crop.circle.fill").font(.title).foregroundStyle(studio.accent)
                        }
                        .frame(width: 26, height: 26)
                        .clipShape(Circle())
                        .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("@\(state.account)").fontWeight(.medium).lineLimit(1)
                            Text(state.repositories.count == 1 ? "1 repository" : "\(state.repositories.count) repositories")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "gearshape").foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                    }.padding(16).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Manage repositories")
            }
        }
        .frame(width: floating ? reader.current.width : nil, height: floating ? reader.current.height : nil)
        .background(studio.canvas)
    }
}

struct WorkspaceRow: View {
    let pull: PullRequest
    let active: Bool
    let select: () -> Void
    @Environment(\.studio) private var studio
    @State private var hovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button(action: select) {
            VStack(alignment: .leading, spacing: studio.compact ? 4 : 7) {
                HStack(spacing: 6) {
                    Text(verbatim: pull.repository).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(verbatim: "#\(pull.number)").monospacedDigit().fixedSize()
                }.font(.system(size: 11, weight: .medium)).foregroundStyle(active ? studio.accent : .secondary)
                Text(verbatim: pull.title).font(.system(size: 13, weight: .semibold))
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    if pull.isDraft { Label("Draft", systemImage: "circle.dashed").fixedSize() }
                    Text(verbatim: "@\(pull.author)").lineLimit(1)
                    Spacer()
                    Text(pull.updatedAt, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                        .lineLimit(1).layoutPriority(1)
                }.font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).padding(.vertical, studio.rowInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(active ? studio.accent.opacity(0.12) : Color.primary.opacity(hovered ? 0.05 : 0), in: shape)
            .overlay(alignment: .leading) {
                if active { Capsule().fill(studio.accent).frame(width: 3, height: 24) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(pull.title)
    }
}
