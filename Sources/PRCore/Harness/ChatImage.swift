import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Only normalized pixels cross the CLI boundary. Keep file names and source metadata out of chat.
public struct ChatImage: Identifiable, Equatable, Sendable {
    public static let limit = 4
    public static let formats: [UTType] = [.png, .jpeg, .heic, .heif, .tiff, .webP, .gif, .bmp]
    private static let maxBytes = 64 * 1024 * 1024

    public let id = UUID()
    public let thumbnail: CGImage
    public let png: Data

    public static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    public init(file: URL) throws {
        guard file.isFileURL, let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              info.isRegularFile == true, let size = info.fileSize else { throw ChatImageError.invalid }
        guard size <= Self.maxBytes else { throw ChatImageError.tooLarge }
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { throw ChatImageError.invalid }
        try self.init(data: data)
    }

    public init(data: Data) throws {
        guard data.count <= Self.maxBytes else { throw ChatImageError.tooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source), Self.formats.contains(where: { $0.identifier == type as String }),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = properties[kCGImagePropertyPixelHeight] as? Int, height > 0
        else { throw ChatImageError.invalid }
        guard width <= 64_000_000 / height else { throw ChatImageError.tooLarge }

        func scaled(_ pixels: Int) throws -> CGImage {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: pixels,
                kCGImageSourceShouldCacheImmediately: true
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else { throw ChatImageError.invalid }
            return image
        }

        let payload = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(payload, UTType.png.identifier as CFString, 1, nil)
        else { throw ChatImageError.invalid }
        CGImageDestinationAddImage(output, try scaled(2560), nil)
        guard CGImageDestinationFinalize(output) else { throw ChatImageError.invalid }
        guard payload.length <= 10 * 1024 * 1024 else { throw ChatImageError.tooLarge }
        png = payload as Data
        thumbnail = try scaled(200)
    }
}

public enum ChatImageError: LocalizedError {
    case invalid, tooLarge, tooMany, unsupported, staging

    public var errorDescription: String? {
        switch self {
        case .invalid: "Couldn’t read this image. Try a PNG, JPEG or HEIC screenshot."
        case .tooLarge: "This image is too large. Crop it or choose a smaller image."
        case .tooMany: "Attach up to \(ChatImage.limit) images at a time."
        case .unsupported: "Choose Codex to ask about images."
        case .staging: "Couldn’t prepare the image for Codex. Check available disk space and retry."
        }
    }
}
