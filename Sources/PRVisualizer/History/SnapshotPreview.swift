import PRCore
import SwiftUI

struct SnapshotPreview: View {
    let scope: DiagramScope
    let entry: DiagramSnapshot
    let archive: DiagramArchive
    let deleted: () -> Void
    @State private var image: CGImage?
    @State private var error: String?
    @State private var zoom: CGFloat = 1
    @State private var confirming = false
    @State private var copied = false

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { area in
                if let image {
                    let fit = min(area.size.width / CGFloat(image.width), area.size.height / CGFloat(image.height))
                    ScrollView([.horizontal, .vertical]) {
                        Image(decorative: image, scale: 1).resizable()
                            .frame(width: CGFloat(image.width) * fit * zoom, height: CGFloat(image.height) * fit * zoom)
                            .frame(minWidth: area.size.width, minHeight: area.size.height)
                    }
                    .accessibilityLabel("Saved \(entry.style.label.title) image")
                } else if error == nil {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .studioPanel(cornerRadius: 13).clipShape(.rect(cornerRadius: 13))
            if let error { Text(error).foregroundStyle(.secondary) }
            HStack(spacing: 9) {
                Group {
                    IconButton(title: "Zoom out", systemImage: "minus") { zoom = max(1, zoom / 1.3) }.disabled(zoom <= 1)
                    Button("Fit") { zoom = 1 }
                    IconButton(title: "Zoom in", systemImage: "plus") { zoom = min(8, zoom * 1.3) }.disabled(zoom >= 8)
                    Spacer()
                    Button(copied ? "Copied" : "Copy image", systemImage: "doc.on.doc") {
                        guard let image else { return }
                        copied = ChatPictureView.copy(image, to: .general)
                        if !copied { error = "Couldn’t copy the image." }
                    }
                }.disabled(image == nil)
                Divider().frame(height: 16)
                Button("Delete", systemImage: "trash", role: .destructive) { confirming = true }
                    .confirmationDialog("Delete this snapshot from the Mac?", isPresented: $confirming, titleVisibility: .visible) {
                        Button("Delete snapshot", role: .destructive) {
                            Task {
                                do {
                                    try await archive.delete(entry.id, in: scope)
                                    deleted()
                                } catch { self.error = error.localizedDescription }
                            }
                        }
                    }
            }.buttonStyle(.borderless)
        }
        .task {
            do {
                let stored = try await archive.image(entry.id, in: scope)
                if !Task.isCancelled { image = stored }
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}
