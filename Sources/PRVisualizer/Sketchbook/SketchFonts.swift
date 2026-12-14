import CoreText
import Foundation

enum SketchFonts {
    /// The fonts are private to this process. Register once before the first sample is drawn.
    static func load() async {
        _ = registered
    }

    private static let registered: Void = {
        for family in ["Figtree", "Caveat"] {
            var url = Bundle.main.url(forResource: family, withExtension: "woff2", subdirectory: "Sketchbook")
            #if DEBUG
            // swift run has no app bundle.
            if url == nil {
                let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().deletingLastPathComponent()
                url = root.appending(path: "Resources/Sketchbook/\(family).woff2")
            }
            #endif
            if let url { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        }
    }()
}
