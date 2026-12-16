import PRCore
import SwiftUI

struct ChatPictureView: View {
    let picture: DiagramQuestions.Picture
    let turns: [DiagramTurn]
    @Environment(\.colorScheme) private var scheme
    @State private var image: CGImage?
    @State private var zoom: CGFloat?
    @State private var copyStatus: String?
    @State private var bank = ChatImageBank()

    var body: some View {
        let view = picture.exploration
        let route = view.route
        let layout = ChatLayout(route, style: view.style, overview: view.depth == .overview, turns: turns)
        let key = "\(view.style)-\(view.depth)-\(view.branch ?? -1)-\(view.active?.id.uuidString ?? "")-\(scheme)"
        ChatStyleBar(view: view)
        Divider()
        Group {
            if let image {
                GeometryReader { area in
                    let height = CGFloat(image.height) / 2
                    let fit = min(area.size.width / layout.size.width, max(1, area.size.height - 46) / height)
                    let scale = zoom ?? min(1.15, max(0.01, fit))
                    VStack(spacing: 0) {
                        ScrollView([.horizontal, .vertical]) {
                            Image(decorative: image, scale: 2)
                                .overlay(alignment: .bottomLeading) {
                                    ZStack(alignment: .topLeading) {
                                        ForEach(layout.boxes.indices, id: \.self) { index in
                                            let rect = layout.boxes[index]
                                            ReplyTarget(node: route.cards[index], turns: turns)
                                                .frame(width: rect.width, height: rect.height)
                                                .position(x: rect.midX, y: rect.midY)
                                        }
                                    }
                                    .frame(width: layout.size.width, height: layout.size.height)
                                }
                                .scaleEffect(scale)
                                .frame(width: layout.size.width * scale, height: height * scale)
                                .frame(minWidth: area.size.width, minHeight: max(1, area.size.height - 46))
                        }
                        .background(scheme == .dark ? Color(white: 0.075) : Color(white: 0.94))
                        .accessibilityLabel("\(route.title). \(route.takeaway)")
                        Divider()
                        HStack(spacing: 6) {
                            IconButton(title: "Zoom out", systemImage: "minus") { zoom = max(0.25, scale / 1.2) }
                                .disabled(scale <= 0.25)
                            Button("\(Int((scale * 100).rounded()))%") { zoom = 1 }
                                .monospacedDigit().buttonStyle(.plain).frame(width: 43).help("Actual size")
                            IconButton(title: "Zoom in", systemImage: "plus") { zoom = min(2, scale * 1.2) }
                                .disabled(scale >= 2)
                            Button("Fit") { zoom = nil }.help("Fit the whole diagram in the window")
                            Spacer()
                            Text(copyStatus ?? "Select a card to read its replies").font(.callout).foregroundStyle(.secondary)
                            Spacer()
                            Button("Copy image", systemImage: "doc.on.doc") {
                                copyStatus = Self.copy(image, to: .general) ? "Image copied" : "Couldn’t copy the image"
                            }.fixedSize().help("Copy the full diagram as a PNG at its original resolution")
                        }
                        .frame(height: 45).padding(.horizontal, 12)
                    }
                }
            } else {
                ContentUnavailableView("Couldn’t draw this diagram", systemImage: "photo.badge.exclamationmark")
            }
        }
        .onChange(of: key, initial: true) {
            zoom = nil
            copyStatus = nil
            image = bank.image(for: key) { ChatDrawing(route: route, layout: layout).render(scheme) }
        }
        .task(id: copyStatus) {
            guard copyStatus != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { copyStatus = nil }
        }
    }

    static func copy(_ image: CGImage, to board: NSPasteboard) -> Bool {
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { return false }
        board.clearContents()
        return board.setData(data, forType: .png)
    }
}

@MainActor
final class ChatImageBank {
    private let cache = NSCache<NSString, CGImage>()

    init() { cache.totalCostLimit = 32 * 1024 * 1024 }

    func image(for key: String, draw: () -> CGImage?) -> CGImage? {
        if let cached = cache.object(forKey: key as NSString) { return cached }
        guard let image = draw() else { return nil }
        cache.setObject(image, forKey: key as NSString, cost: image.height * image.bytesPerRow)
        return image
    }
}

private struct ChatStyleBar: View {
    @Bindable var view: ChatExploration

    var body: some View {
        HStack(spacing: 12) {
            Picker("Style", selection: $view.style) {
                ForEach(VisualMode.allCases, id: \.self) { mode in
                    Label(mode.label.title, systemImage: mode.label.systemImage).tag(mode)
                }
            }
            .labelsHidden().frame(width: 150).help("Change style locally using the same diagram")
            Picker("Depth", selection: $view.depth) {
                Text("Overview").tag(ChatDepth.overview)
                Text("Details").tag(ChatDepth.details)
                if view.selected != nil { Text("Example").tag(ChatDepth.example) }
            }
            .labelsHidden().pickerStyle(.segmented).fixedSize()
            Spacer(minLength: 0)
            if view.map.endings.count > 1 && view.active == nil {
                Picker("Path", selection: Binding(get: { view.branch }, set: { view.ending = $0 })) {
                    if view.style != .walkthrough { Text("All paths").tag(nil as Int?) }
                    ForEach(view.map.endings, id: \.self) { i in
                        Text(verbatim: view.map.diagram.nodes[i].title).tag(Optional(i))
                    }
                }
                .labelsHidden().frame(maxWidth: 202).help("Follow a path to one outcome")
            }
        }
        .padding(.horizontal, 14).frame(height: 44)
    }
}

private struct ReplyTarget: View {
    let node: ChatRoute.Card
    let turns: [DiagramTurn]
    @State private var hovered = false
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            RoundedRectangle(cornerRadius: 15).strokeBorder(.tint.opacity(hovered || showing ? 0.9 : 0), lineWidth: 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }
        .accessibilityLabel("\(node.relation). \(node.title). \(node.detail). Show source replies")
        .help("Read the replies behind \(node.title)")
        .popover(isPresented: $showing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(node.replies.sorted(), id: \.self) { number in
                        if turns.indices.contains(number - 1) {
                            let turn = turns[number - 1]
                            Text("Reply \(number)").font(.caption.bold()).foregroundStyle(.secondary)
                            if !turn.images.isEmpty { ChatImages(images: turn.images) }
                            Text(verbatim: turn.question).font(.headline)
                            Text(verbatim: turn.response.answer).lineSpacing(2)
                            ForEach(turn.response.files, id: \.self) { path in
                                Text(verbatim: path).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                            }
                            if number != node.replies.max() { Divider() }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled).padding(18)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: 370).frame(maxHeight: 380)
        }
    }
}
