import Foundation
import PRCore

/// An allowlist of non-identifying facts. Do not include environment values, CLI output or workspace data.
struct SetupReport: Equatable {
    let github, codex, claude: Bool

    static func detect() async -> Self {
        let runner = HarnessClient()
        async let github = GitHubClient.isCLIAvailable()
        async let codex = runner.isAvailable(.codex)
        async let claude = runner.isAvailable(.claude)
        return await Self(github: github, codex: codex, claude: claude)
    }

    var text: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "development"
        let build = info?["CFBundleVersion"] as? String ?? "local"
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        return """
        PR Visualizer \(version) (\(build))
        macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion) · \(arch)
        GitHub CLI \(github ? "found" : "missing")
        Codex CLI \(codex ? "found" : "missing")
        Claude Code \(claude ? "found" : "missing")
        """
    }
}

enum ProjectLinks {
    private static let project = URL(string: "https://github.com/ameya-deshmukh/pr-visualizer")!
    static let guide = project.appending(path: "blob/main/docs/guide.md")
    static let releases = project.appending(path: "releases")
}
