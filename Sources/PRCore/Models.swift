import Foundation

public struct PullRequest: Identifiable, Hashable, Sendable {
    public let repository: String
    public let number: Int
    public let title: String
    public let author: String
    public let base: String
    public let head: String
    public let headSHA: String
    public let updatedAt: Date
    public internal(set) var isDraft: Bool
    public let body: String

    public var id: String { "\(repository.lowercased())#\(number)" }
    package func sameContent(as other: PullRequest?) -> Bool {
        guard var other else { return false }
        other.isDraft = isDraft
        return self == other
    }

    public var url: URL? { URL(string: "https://github.com/\(repository)/pull/\(number)") }

    public init(repository: String, number: Int, title: String, author: String,
                base: String, head: String, headSHA: String, updatedAt: Date,
                isDraft: Bool, body: String = "") {
        self.repository = repository
        self.number = number
        self.title = title
        self.author = author
        self.base = base
        self.head = head
        self.headSHA = headSHA
        self.updatedAt = updatedAt
        self.isDraft = isDraft
        self.body = body
    }
}

package enum PatchLimits {
    package static let perFile = 12 * 1024
    package static let perPull = 96 * 1024
}

extension String {
    func utf8Prefix(_ bytes: Int) -> String {
        String(decoding: utf8.prefix(bytes), as: UTF8.self)
    }
}

public struct ChangedFile: Identifiable, Hashable, Sendable {
    public let path: String
    public let status: String
    public let additions: Int
    public let deletions: Int
    public let patch: String?
    public var id: String { path }

    public init(path: String, status: String, additions: Int, deletions: Int, patch: String?) {
        self.path = path
        self.status = status
        self.additions = additions
        self.deletions = deletions
        self.patch = patch
    }
}

public enum VisualMode: String, CaseIterable, Codable, Sendable {
    case sketchbook, eagle, flow, impact, walkthrough
}

public enum VisualResult: Hashable, Sendable {
    case sketchbook(Sketchbook)
    case eagle(RepositoryMap, EagleScenario)
    case steps(Visualization)
}

public enum Harness: String, CaseIterable, Codable, Sendable {
    case codex, claude
}

public enum ReviewPriority: String, Codable, CaseIterable, Sendable {
    case low, medium, high
}

public struct Visualization: Codable, Hashable, Sendable {
    public let summary: String
    public let steps: [VisualStep]

    public init(summary: String, steps: [VisualStep]) {
        self.summary = summary
        self.steps = steps
    }
}

public struct VisualStep: Codable, Hashable, Sendable {
    public let title: String
    public let detail: String
    public let priority: ReviewPriority
    public let files: [String]
    /// Zero-based indices of preceding steps this change depends on.
    public let dependsOn: [Int]

    public init(title: String, detail: String, priority: ReviewPriority,
                files: [String], dependsOn: [Int]) {
        self.title = title
        self.detail = detail
        self.priority = priority
        self.files = files
        self.dependsOn = dependsOn
    }
}
