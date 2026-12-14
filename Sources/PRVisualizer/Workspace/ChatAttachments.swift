import AppKit
import Observation
import PRCore
import UniformTypeIdentifiers

/// Images visible in the composer are the only ones sent with the next question.
@MainActor @Observable
final class ChatAttachments {
    private(set) var images: [ChatImage] = []
    private(set) var error: String?
    private var task: Task<Void, Never>?
    var loading: Bool { task != nil }
    func dismissError() { error = nil }

    func reset(to images: [ChatImage] = []) {
        task?.cancel()
        task = nil
        error = nil
        self.images = images
    }

    func remove(_ image: ChatImage) {
        images.removeAll { $0.id == image.id }
        error = nil
    }

    func add(files: [URL]) {
        load(count: files.count) { try await Self.decode(file: files[$0]) }
    }

    func add(data: Data) {
        load(count: 1) { _ in try await Self.decode(data: data) }
    }

    func add(providers: [NSItemProvider]) {
        load(count: providers.count) { index in
            let provider = providers[index]
            let file = provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
            let type = file ? .fileURL : ChatImage.formats.first {
                provider.hasItemConformingToTypeIdentifier($0.identifier)
            } ?? UTType.image
            let data = try await withCheckedThrowingContinuation { (result: CheckedContinuation<Data, Error>) in
                provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                    if let data { result.resume(returning: data) }
                    else { result.resume(throwing: ChatImageError.invalid) }
                }
            }
            try Task.checkCancellation()
            if file {
                guard let url = URL(dataRepresentation: data, relativeTo: nil) else { throw ChatImageError.invalid }
                return try await Self.decode(file: url)
            }
            return try await Self.decode(data: data)
        }
    }

    private func load(count: Int, image: @escaping @MainActor (Int) async throws -> ChatImage) {
        guard !loading, count > 0 else { return }
        guard images.count + count <= ChatImage.limit else {
            error = ChatImageError.tooMany.localizedDescription
            return
        }
        error = nil
        task = Task {
            defer { if !Task.isCancelled { task = nil } }
            do {
                var batch: [ChatImage] = []
                for index in 0..<count {
                    try Task.checkCancellation()
                    batch.append(try await image(index))
                }
                try Task.checkCancellation()
                images += batch
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    // Decode away from the UI thread, including file reads for Finder drops.
    nonisolated private static func decode(file: URL) async throws -> ChatImage {
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        return try ChatImage(file: file)
    }

    nonisolated private static func decode(data: Data) async throws -> ChatImage {
        try ChatImage(data: data)
    }
}
