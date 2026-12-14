import Foundation

enum ConflictError: LocalizedError {
    case unsupported, tooLarge, ambiguous, git, push

    var errorDescription: String? {
        switch self {
        case .unsupported:
            "This merge needs manual review. Only ordinary UTF-8 text conflicts on the same repository are supported."
        case .tooLarge:
            "This conflict is too large for a complete preview. Resolve it manually."
        case .ambiguous:
            "Codex couldn’t safely resolve every conflict. No changes were pushed."
        case .git:
            "Couldn’t prepare the merge. Check Git, repository read access and your connection, then refresh."
        case .push:
            "Couldn’t confirm the push. Refresh before retrying. Check the branch revision, rules and Contents write access."
        }
    }
}

package struct ConflictEdit: Identifiable, Sendable {
    package let id: Int
    package let path: String
    package let line: Int
    package let ours, theirs, replacement: [String]
    package let reason: String
}

/// Only replace complete conflict blocks. Paths, modes and all surrounding bytes come from Git.
struct ConflictFile: Sendable {
    struct Block: Sendable {
        let range: Range<Int>
        let ours, theirs: [String]
    }
    let path, mode: String
    let lines: [String]
    let blocks: [Block]
    private let separator: String

    init(path: String, mode: String, blob: Data, head: String, base: String) throws {
        guard let text = String(data: blob, encoding: .utf8), !text.contains("\0") else {
            throw ConflictError.unsupported
        }
        let crlf = text.contains("\r\n")
        let normalized = crlf ? text.replacingOccurrences(of: "\r\n", with: "\n") : text
        guard !normalized.contains("\r"), !crlf || !text.contains("\n") else { throw ConflictError.unsupported }
        let lines = normalized.components(separatedBy: "\n")
        var blocks: [Block] = []
        var start: Int?, middle: Int?
        for (index, line) in lines.enumerated() where Self.isMarker(line) {
            switch line {
            case "<<<<<<< \(head)" where start == nil:
                start = index
            case "=======" where start != nil && middle == nil:
                middle = index
            case ">>>>>>> \(base)":
                guard let first = start, let divider = middle else { throw ConflictError.unsupported }
                blocks.append(Block(range: first..<(index + 1), ours: Array(lines[(first + 1)..<divider]),
                                    theirs: Array(lines[(divider + 1)..<index])))
                start = nil
                middle = nil
            default: throw ConflictError.unsupported
            }
        }
        guard !blocks.isEmpty, start == nil else { throw ConflictError.unsupported }
        self.path = path
        self.mode = mode
        self.lines = lines
        self.blocks = blocks
        separator = crlf ? "\r\n" : "\n"
    }

    static func isMarker(_ line: String) -> Bool {
        ["<<<<<<<", "=======", ">>>>>>>", "|||||||"].contains { line.hasPrefix($0) }
    }

    func resolved(with edits: [ConflictEdit]) throws -> Data {
        let local = edits.filter { $0.path == path }
        guard local.count == blocks.count else { throw ConflictError.ambiguous }
        var result = lines
        for (block, edit) in zip(blocks, local).reversed() {
            guard edit.line == block.range.lowerBound + 1 else { throw ConflictError.ambiguous }
            result.replaceSubrange(block.range, with: edit.replacement)
        }
        return Data(result.joined(separator: separator).utf8)
    }
}
