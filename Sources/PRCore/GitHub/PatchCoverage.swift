import Foundation

package extension ChangedFile {
    /// Return only complete, count-checked head-side coordinates for GitHub's unified diff.
    var addedLines: [Int] { addedRows.keys.sorted() }

    var addedRows: [Int: Int] {
        guard let patch, additions > 0 else { return [:] }
        var before = 0, after = 0, next = 0, removed = 0
        var lines: [Int: Int] = [:]
        for (offset, row) in patch.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n").enumerated() {
            if row.isEmpty { continue }
            if let header = row.prefixMatch(of: /@@ -[0-9]+(?:,([0-9]+))? \+([0-9]+)(?:,([0-9]+))? @@/) {
                guard before == 0, after == 0, let old = Int(header.1 ?? "1"),
                      let start = Int(header.2), let new = Int(header.3 ?? "1"),
                      start >= next, start <= Int32.max, start > 0 || new == 0 else { return [:] }
                before = old
                after = new
                next = start
                continue
            }
            if row == #"\ No newline at end of file"# { continue }
            switch row.first {
            case "+": lines[next] = offset
            case "-": removed += 1
            case " ": break
            default: return [:]
            }
            if row.first != "+" { before -= 1 }
            if row.first != "-" { after -= 1; next += 1 }
            guard before >= 0, after >= 0 else { return [:] }
        }
        guard before == 0, after == 0, lines.count == additions, removed == deletions else { return [:] }
        return lines
    }
}

package struct PatchCoverage: Equatable, Sendable {
    package let executed, missed, unknown: Int
    package let missedLines: [String: [Int]]

    init(report: Data, pull: PullRequest, files: [ChangedFile], run: Int, attempt: Int) throws {
        struct Report: Decodable {
            let version, number, run, attempt: Int
            let repository, head: String
            let files: [String: [Int: UInt64]]
        }
        guard let measurement = try? JSONDecoder().decode(Report.self, from: report),
              measurement.version == 1, measurement.repository == pull.repository,
              measurement.number == pull.number, measurement.head == pull.headSHA,
              measurement.run == run, measurement.attempt == attempt,
              !measurement.files.isEmpty, measurement.files.allSatisfy({ path, counts in
                  path.hasPrefix("Sources/") && !path.split(separator: "/").contains("..") &&
                  counts.keys.allSatisfy { $0 > 0 }
              }) else { throw GitHubFailure("The coverage report doesn’t match this review.") }

        var total = 0, hits = 0, misses = 0
        var uncovered: [String: [Int]] = [:]
        for file in files {
            guard file.additions >= 0, file.additions <= Int32.max else {
                throw GitHubFailure("Invalid changed-line count.")
            }
            total += file.additions
            guard let counts = measurement.files[file.path] else { continue }
            for line in file.addedLines {
                // LCOV can export wrapped counters near UInt64.max. Leave only that line unmeasured.
                guard let count = counts[line], count <= UInt64(Int64.max) else { continue }
                if count > 0 { hits += 1 }
                else {
                    uncovered[file.path, default: []].append(line)
                    misses += 1
                }
            }
        }
        executed = hits
        missed = misses
        unknown = total - hits - misses
        missedLines = uncovered
    }
}
