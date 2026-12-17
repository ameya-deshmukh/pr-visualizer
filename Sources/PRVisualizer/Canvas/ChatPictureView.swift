import PRCore
import SwiftUI

struct ChatPictureView: View {
    let picture: DiagramQuestions.Picture
    let turns: [DiagramTurn]
    @Environment(\.colorScheme) private var scheme
    @Environment(\.studio) private var studio
    @State private var image: CGImage?
    @State private var zoom: CGFloat?
    @State private var copyStatus: String?
    @State private var bank = ChatImageBank()
    @State private var player: ChatPlayback?
    @State private var reveal: Int?

    var body: some View {
        let view = picture.exploration
        let route = view.route
        let layout = ChatLayout(route, style: view.style, overview: view.depth == .overview, turns: turns)
        let path = "\(view.branch ?? -1)-\(view.active?.id.uuidString ?? "")"
        let key = "\(view.style)-\(view.depth)-\(path)-\(scheme)"
        ChatStyleBar(view: view, player: $player)
            .padding(.bottom, studio.compact ? 6 : 10)
        Group {
            if let image {
                GeometryReader { area in
                    let height = CGFloat(image.height) / 2
                    let current = player?.current.flatMap { route.cards.indices.contains($0) ? $0 : nil }
                    let caption = area.size.height >= 310 && current != nil
                    let controls: CGFloat = studio.compact ? 42 : 56
                    let available = max(1, area.size.height - controls - (caption ? 50 : 0))
                    let fit = min(area.size.width / layout.size.width, available / height)
                    let scale = zoom ?? min(1.15, max(0.01, fit))
                    VStack(spacing: 0) {
                        ScrollView([.horizontal, .vertical]) {
                            Image(decorative: image, scale: 2)
                                .overlay(alignment: .bottomLeading) {
                                    ZStack(alignment: .topLeading) {
                                        if let current {
                                            ChatHighlight(index: current, route: route, layout: layout)
                                                .id(current)
                                        }
                                        ForEach(layout.boxes.indices, id: \.self) { index in
                                            let rect = layout.boxes[index]
                                            ReplyTarget(node: route.cards[index], turns: turns, map: view.map) {
                                                player = ChatPlayback(route, through: index)
                                            } showSource: { source in
                                                reveal = source
                                                view.ending = nil
                                                view.style = .flow
                                                view.depth = .details
                                            }
                                                .frame(width: rect.width, height: rect.height)
                                                .position(x: rect.midX, y: rect.midY)
                                        }
                                    }
                                    .frame(width: layout.size.width, height: layout.size.height)
                                }
                                .scaleEffect(scale)
                                .frame(width: layout.size.width * scale, height: height * scale)
                                .frame(minWidth: area.size.width, minHeight: available)
                        }
                        .clipShape(.rect(cornerRadius: 16))
                        .studioPanel(cornerRadius: 16)
                        .accessibilityLabel("\(route.title). \(route.takeaway)")
                        if caption, let current {
                            ChatCaption(card: route.cards[current], map: view.map)
                                .frame(height: 50)
                        }
                        HStack(spacing: 6) {
                            zoomControls(scale).frame(maxWidth: .infinity, alignment: .leading)
                            ChatTransport(route: route, player: $player, compact: area.size.width < 650)
                                .buttonStyle(.borderless)
                                .padding(.horizontal, 8).frame(height: studio.compact ? 30 : 36)
                                .studioGlass(cornerRadius: 18)
                            copyButton(image).frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .frame(height: controls)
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
        .onChange(of: path) {
            player = reveal.map { ChatPlayback(route, through: $0) }
            reveal = nil
        }
        .onChange(of: player?.running) {
            if player?.running == true { zoom = nil }
        }
        .task(id: copyStatus) {
            guard copyStatus != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled { copyStatus = nil }
        }
    }

    private func zoomControls(_ scale: CGFloat) -> some View {
        HStack(spacing: 2) {
            IconButton(title: "Zoom out", systemImage: "minus") { zoom = max(0.25, scale / 1.2) }
                .disabled(scale <= 0.25)
            Button("\(Int((scale * 100).rounded()))%") { zoom = 1 }
                .monospacedDigit().buttonStyle(.plain).frame(width: 43).help("Actual size")
            IconButton(title: "Zoom in", systemImage: "plus") { zoom = min(2, scale * 1.2) }
                .disabled(scale >= 2)
            Divider().frame(height: 15)
            Button("Fit") { zoom = nil }
                .buttonStyle(.borderless).fontWeight(.medium).padding(.horizontal, 9)
                .help("Fit the whole diagram in the window")
        }
        .padding(.horizontal, 4).frame(height: studio.compact ? 30 : 36)
        .studioGlass(cornerRadius: 18)
    }

    private func copyButton(_ image: CGImage) -> some View {
        Button {
            copyStatus = Self.copy(image, to: .general) ? "Image copied" : "Couldn’t copy the image"
        } label: {
            Label(copyStatus ?? "Copy image", systemImage: "doc.on.doc")
                .font(.callout.weight(.semibold)).foregroundStyle(studio.accent)
                .padding(.horizontal, 14).frame(height: studio.compact ? 30 : 36)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain).fixedSize()
        .studioGlass(cornerRadius: 18, interactive: true)
        .help("Copy the full diagram as a PNG at its original resolution")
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
    @Binding var player: ChatPlayback?
    @Environment(\.studio) private var studio
    @State private var showingSteps = false
    var reader = ReaderSize(name: "steps", width: 380, height: 380)

    var body: some View {
        HStack(spacing: 7) {
            Picker("Style", selection: $view.style) {
                ForEach(VisualMode.allCases, id: \.self) { mode in
                    Label(mode.label.title, systemImage: mode.label.systemImage).tag(mode)
                }
            }
            .labelsHidden().fixedSize().frame(maxWidth: .infinity, alignment: .leading)
            .help("Change style locally using the same diagram")
            Picker("Depth", selection: $view.depth) {
                Text("Overview").tag(ChatDepth.overview)
                Text("Details").tag(ChatDepth.details)
                if view.selected != nil { Text("Example").tag(ChatDepth.example) }
            }
            .labelsHidden().pickerStyle(.segmented).fixedSize()
            path
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 9).frame(height: studio.compact ? 34 : 40)
        .studioGlass(cornerRadius: 17)
    }

    @ViewBuilder private var path: some View {
        if let entry = view.active {
            Button("\(entry.example.steps.count) steps", systemImage: "list.number") {
                if player?.running == true { player?.toggle() }
                showingSteps = true
            }
            .help("Jump to a step and see where the diagram applies")
            .popover(isPresented: $showingSteps) {
                steps(view.route)
            }
        } else if view.map.endings.count > 1 {
            Picker("Path", selection: Binding(get: { view.branch }, set: { view.ending = $0 })) {
                if view.style != .walkthrough { Text("All paths").tag(nil as Int?) }
                ForEach(view.map.endings, id: \.self) { i in
                    Text(verbatim: view.map.diagram.nodes[i].title).tag(Optional(i))
                }
            }
            .labelsHidden().frame(maxWidth: 202, alignment: .trailing).help("Follow a path to one outcome")
        } else {
            Spacer(minLength: 0)
        }
    }

    private func steps(_ route: ChatRoute) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: route.takeaway).foregroundStyle(.secondary)
                ForEach(route.cards.indices, id: \.self) { index in
                    let card = route.cards[index]
                    Button {
                        player = ChatPlayback(route, through: index)
                        showingSteps = false
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(index + 1). \(card.title)").font(.headline)
                            Text(verbatim: card.detail)
                            if let source = card.source {
                                Label(view.map.diagram.nodes[source].title, systemImage: "arrow.turn.down.right")
                                    .font(.callout).foregroundStyle(.tint)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Divider()
                }
            }.padding(16)
        }.readerPopover(reader, title: route.title)
    }
}

private struct ReplyTarget: View {
    let node: ChatRoute.Card
    let turns: [DiagramTurn]
    let map: ChatMap
    let select: () -> Void
    let showSource: (Int) -> Void
    @State private var hovered = false
    @State private var showing = false
    var reader = ReaderSize(name: "replies", width: 370, height: 380)

    var body: some View {
        Button {
            select()
            showing = true
        } label: {
            RoundedRectangle(cornerRadius: 15).strokeBorder(.tint.opacity(hovered || showing ? 0.9 : 0), lineWidth: 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovered = $0 }
        .accessibilityLabel("\(node.relation). \(node.title). \(node.detail). Show details")
        .help(node.replies.isEmpty ? node.detail : "Read the replies behind \(node.title)")
        .popover(isPresented: $showing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: node.detail)
                    if let value = node.value {
                        Label("Example · \(value)", systemImage: "sparkles").foregroundStyle(.secondary)
                        if let source = node.source {
                            Button("Show “\(map.diagram.nodes[source].title)” on map") {
                                showing = false
                                showSource(source)
                            }
                        }
                    }
                    if !node.replies.isEmpty { Divider() }
                    ForEach(node.replies.sorted(), id: \.self) { number in
                        if turns.indices.contains(number - 1) {
                            let turn = turns[number - 1]
                            Text("Reply \(number)").font(.caption.bold()).foregroundStyle(.secondary)
                            if !turn.images.isEmpty { ChatImages(images: turn.images) }
                            SentMessage(text: turn.question).padding(.leading, 24)
                            Text(verbatim: turn.response.answer).lineSpacing(2)
                                .modifier(ChatBubble(outgoing: false))
                            ForEach(turn.response.files, id: \.self) { path in
                                Text(verbatim: path).font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
                            }
                            if number != node.replies.max() { Divider() }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled).padding(18)
            }
            .scrollBounceBehavior(.basedOnSize)
            .readerPopover(reader, title: node.title)
        }
    }
}
