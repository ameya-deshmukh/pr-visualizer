import PRCore
import SwiftUI
import UniformTypeIdentifiers

struct AttachImagesButton: View {
    let attachments: ChatAttachments
    @State private var choosing = false

    var body: some View {
        Button("Attach images", systemImage: "paperclip") { choosing = true }
            .labelStyle(.iconOnly)
            .help("Attach images, drop them here or paste a screenshot (⌘V)")
            .disabled(attachments.loading || attachments.images.count >= ChatImage.limit)
            .fileImporter(isPresented: $choosing, allowedContentTypes: ChatImage.formats,
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { attachments.add(files: urls) }
            }
    }
}

struct ChatImages: View {
    let images: [ChatImage]
    var remove: ((ChatImage) -> Void)?
    @State private var preview: ChatImage?
    var reader = ReaderSize(name: "image preview", width: 660, height: 440)

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Array(images.enumerated()), id: \.element.id) { index, image in
                Button {
                    preview = image
                } label: {
                    Image(decorative: image.thumbnail, scale: 1)
                        .resizable().scaledToFit()
                        .frame(width: 68, height: 44)
                        .background(.primary.opacity(0.06))
                        .clipShape(.rect(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.18)))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Preview image \(index + 1)")
                .help("Preview image \(index + 1)")
                .contextMenu {
                    Button("Copy Image") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setData(image.png, forType: .png)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let remove {
                        Button {
                            remove(image)
                        } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 16))
                                .symbolRenderingMode(.palette).foregroundStyle(.white, Color.black.opacity(0.8))
                                .background(.white, in: Circle())
                        }
                        .offset(x: 5, y: -5)
                        .help("Remove image \(index + 1)")
                        .accessibilityLabel("Remove image \(index + 1)")
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .sheet(item: $preview) { image in
            VStack(alignment: .trailing, spacing: 12) {
                if let full = NSImage(data: image.png) {
                    Image(nsImage: full).resizable().scaledToFit()
                        .readerFrame(reader)
                        .accessibilityLabel("Image preview")
                }
                HStack {
                    reader.controls
                    Button("Done") { preview = nil }.keyboardShortcut(.cancelAction)
                }
            }
            .padding()
        }
    }
}
