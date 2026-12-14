import Foundation

/// Finder can launch the app with a minimal PATH. Each CLI chooses its fallback order.
enum ExecutableSearch {
    static let path = (ProcessInfo.processInfo.environment["PATH"] ?? "")
        .split(separator: ":").filter { $0.hasPrefix("/") }.map(String.init)
    static let homebrew = ["/opt/homebrew/bin", "/usr/local/bin"]
    static let localBin = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".local/bin").path

    static func find(_ name: String, in directories: [String]) -> URL? {
        directories.lazy.map { URL(fileURLWithPath: "\($0)/\(name)") }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}
