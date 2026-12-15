import PRCore
import SwiftUI

struct Inbox: View {
    @Bindable var state: Workspace
    let manage: () -> Void
    @State private var scrollTarget: PullRequest.ID?
    @FocusState private var searching: Bool
    @Environment(\.colorScheme) private var scheme

    private var accent: Color { state.mode.accent(in: scheme) }

    private var emptyMessage: String {
        if !state.filter.isEmpty { return "No matching PRs" }
        if state.refreshing { return "Refreshing…" }
        return state.repositories.isEmpty ? "No repositories selected" : "No open pull requests"
    }

    var body: some View {
        let visible = state.visiblePulls
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if state.mode.illustrated {
                    Image(systemName: state.mode == .eagle ? "bird.fill" : "book.closed.fill").font(.title2).foregroundStyle(accent)
                        .accessibilityHidden(true)
                }
                Text("Pull requests").font(.title2.weight(.semibold))
                Text("\(state.pulls.count)").font(.caption.bold()).monospacedDigit()
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.secondary.opacity(0.12), in: Capsule())
                Spacer()
                if state.refreshing {
                    ProgressView().controlSize(.small).frame(width: 28, height: 28)
                } else if !state.isSample {
                    IconButton(title: "Refresh", systemImage: "arrow.clockwise") { state.refresh() }
                        .foregroundStyle(.secondary).help("Refresh pull requests (⌘R)")
                }
            }.frame(minHeight: 28).padding(.horizontal, 16)
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                TextField("Filter open PRs", text: $state.filter)
                    .textFieldStyle(.plain).focused($searching).foregroundStyle(.primary)
                if !state.filter.isEmpty {
                    IconButton(title: "Clear", systemImage: "xmark.circle.fill", size: 24) { state.filter = "" }
                        .help("Clear filter")
                } else {
                    Text("⌘F").font(.caption).frame(width: 24, height: 24)
                }
            }
            .foregroundStyle(.secondary).padding(4).padding(.leading, 5)
            .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.primary.opacity(0.06)))
            .padding(.horizontal, 14).padding(.vertical, 12)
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
                LazyVStack(alignment: .leading, spacing: 5) {
                    if visible.isEmpty {
                        Text(emptyMessage)
                            .foregroundStyle(.secondary).padding(.horizontal, 8)
                    }
                    ForEach(visible) { pull in
                        row(pull).padding(.bottom, pull.id == visible.last?.id ? 8 : 0)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 8)
            }
            .scrollPosition(id: $scrollTarget)
            .onChange(of: state.selected?.id, initial: true) { _, id in scrollTarget = id }
            Divider()
            if state.isSample {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Sample workspace", systemImage: "square.stack.3d.up").font(.headline)
                    Text("Connect to explore your own pull requests.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Button(action: manage) {
                        Label("Connect GitHub", systemImage: "link")
                            .frame(maxWidth: .infinity).padding(.vertical, 3)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                }.padding(16)
            } else {
                Button(action: manage) {
                    HStack(spacing: 10) {
                        AsyncImage(url: state.avatarURL) { image in
                            image.renderingMode(.original).resizable().scaledToFill()
                        } placeholder: {
                            Image(systemName: "person.crop.circle.fill").font(.title).foregroundStyle(accent)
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
    }

    private func row(_ pull: PullRequest) -> some View {
        let active = state.selected?.id == pull.id
        let shape = RoundedRectangle(cornerRadius: 12)
        return Button {
            if !active { state.select(pull) }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: pull.isDraft ? "circle.dashed" : "arrow.triangle.pull")
                        .foregroundStyle(pull.isDraft ? Color.secondary : .green)
                    Text(pull.repository).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text("#\(pull.number)").monospacedDigit()
                }.font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Text(pull.title).font(.system(size: 13, weight: .semibold))
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 5) {
                    if pull.isDraft { Text("Draft  ·") }
                    Text("@\(pull.author)").lineLimit(1)
                    Spacer()
                    Text(pull.updatedAt, format: .relative(presentation: .numeric, unitsStyle: .abbreviated))
                }.font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(active ? accent.opacity(0.12) : .clear, in: shape)
            .overlay(shape.strokeBorder(active ? accent.opacity(0.19) : .clear))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .help(pull.title)
    }
}
