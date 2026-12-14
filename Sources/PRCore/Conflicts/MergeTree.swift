import Foundation

/// Parse the NUL-delimited merge-tree protocol. Reject a structural conflict even when
/// Git also returned regular files with conflict markers in the same merge.
struct MergeTree {
    let tree: String
    let paths: [String: String]

    init(_ data: Data) throws {
        guard let text = String(data: data, encoding: .utf8) else { throw ConflictError.unsupported }
        var fields = text.components(separatedBy: "\0").makeIterator()
        guard let tree = fields.next(), tree.wholeMatch(of: /[0-9a-f]{40}/) != nil else {
            throw ConflictError.unsupported
        }
        var modes: [String: String] = [:]
        var stages: [String: Set<String>] = [:]
        while let record = fields.next(), !record.isEmpty {
            let pair = record.split(separator: "\t", maxSplits: 1)
            guard pair.count == 2 else { throw ConflictError.unsupported }
            let path = String(pair[1]), info = pair[0].split(separator: " ")
            guard path.isVisualText(limit: 1024), info.count == 3,
                  info[0] == "100644" || info[0] == "100755",
                  !path.hasPrefix("/"), !path.split(separator: "/").contains(".."),
                  modes[path] == nil || modes[path] == String(info[0]) else { throw ConflictError.unsupported }
            modes[path] = String(info[0])
            stages[path, default: []].insert(String(info[2]))
        }
        var conflicts = Set<String>()
        while let count = fields.next(), !count.isEmpty {
            guard count == "1", let path = fields.next(), let type = fields.next(), fields.next() != nil else {
                throw ConflictError.unsupported
            }
            switch type {
            case "Auto-merging": continue
            case "CONFLICT (contents)": conflicts.insert(path)
            default: throw ConflictError.unsupported
            }
        }
        guard !modes.isEmpty, conflicts == Set(modes.keys),
              stages.values.allSatisfy({ $0 == ["1", "2", "3"] || $0 == ["2", "3"] }) else {
            throw ConflictError.unsupported
        }
        guard modes.count <= 40 else { throw ConflictError.tooLarge }
        self.tree = tree
        paths = modes
    }
}
