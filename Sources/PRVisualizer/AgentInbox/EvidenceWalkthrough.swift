import PRCore
import SwiftUI

enum EvidenceSection: String, CaseIterable {
    case behavior = "Behavior", implementation = "Implementation", tests = "Tests"

    var icon: String {
        switch self {
        case .behavior: "rectangle.on.rectangle"
        case .implementation: "chevron.left.forwardslash.chevron.right"
        case .tests: "checkmark.diamond"
        }
    }

    static func section(for file: ChangedFile) -> Self {
        let path = file.path.lowercased().split(separator: "/").map(String.init)
        let name = path.last ?? ""
        let stem = name.split(separator: ".").first ?? ""
        if path.contains(where: ["tests", "test", "__tests__", "spec", "fixtures"].contains) ||
            name.hasPrefix("test_") || name.contains(".test.") || name.contains(".spec.") ||
            stem.hasSuffix("_test") || stem.hasSuffix("_spec") || stem.hasSuffix("tests") {
            return .tests
        }
        if path.contains(where: ["ui", "views", "pages", "docs", "screens", "routes", "api"].contains) ||
            [".md", ".strings", ".html", ".css", ".tsx", ".jsx"].contains(where: name.hasSuffix) ||
            stem.hasSuffix("view") || file.patch?.contains(": View {") == true {
            return .behavior
        }
        return .implementation
    }
}

struct EvidenceHunk: Equatable {
    let line: Int?
    let title: String

    static func hunks(in file: ChangedFile) -> [Self] {
        guard let patch = file.patch, !patch.isEmpty else {
            return [Self(line: nil, title: "No patch available")]
        }
        let additions = file.addedLines
        guard additions.count == file.additions else {
            return [Self(line: nil, title: "Partial patch")]
        }
        var result: [Self] = []
        var title = "", offset = 0, anchored = false
        for row in patch.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n") {
            if row.hasPrefix("@@") {
                anchored = false
                title = row.components(separatedBy: "@@").dropFirst(2).joined(separator: "@@")
                    .trimmingCharacters(in: .whitespaces)
            } else if row.hasPrefix("+"), additions.indices.contains(offset) {
                if !anchored {
                    let code = row.dropFirst().trimmingCharacters(in: .whitespaces)
                    let label = title.isEmpty ? code : title
                    result.append(Self(line: additions[offset], title: label.isEmpty ? "Added lines" : label))
                    anchored = true
                }
                offset += 1
            }
        }
        if !result.isEmpty { return result }
        return [Self(line: nil, title: file.deletions > 0 ? "Removed lines" : "File change")]
    }
}

struct EvidenceWalkthrough: View {
    let files: [ChangedFile]
    let coverage: PatchCoverage?
    let loading: Bool
    let inspect: (ChangedFile, Int?) -> Void

    @Environment(\.studio) private var studio
    @State private var expanded: Set<EvidenceSection> = []
    @State private var missedIndex = 0
    private var accent: Color { studio.accent }
    private var executed: Color { StudioAccent.jade.color(dark: studio.dark) }
    private var warning: Color { StudioAccent.orange.color(dark: studio.dark) }

    var body: some View {
        VStack(alignment: .leading, spacing: studio.compact ? 12 : 16) {
            coverageStrip
            if !files.isEmpty {
                let groups = Dictionary(grouping: files, by: EvidenceSection.section)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Walkthrough").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Text("Grouped by file role").font(.callout).foregroundStyle(.secondary)
                    }.padding(.bottom, 8)
                    ForEach(EvidenceSection.allCases, id: \.self) { section in
                        if let group = groups[section] {
                            Divider().opacity(studio.highContrast ? 1 : 0.7)
                            sectionRow(section, files: group)
                        }
                    }
                }
            }
        }
        .font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: files) { expanded.removeAll(); missedIndex = 0 }
        .onChange(of: coverage) { missedIndex = 0 }
    }

    private var coverageStrip: some View {
        VStack(alignment: .leading, spacing: studio.compact ? 5 : 8) {
            HStack(spacing: 10) {
                Text("Coverage").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                InboxShortcut(key: InboxCommand.evidence.key).foregroundStyle(.secondary).help("Focus evidence")
                Spacer(minLength: 0)
                if let coverage {
                    metric("Executed", count: coverage.executed, color: executed)
                    metric("Missed", count: coverage.missed, color: warning)
                    metric("Unknown", count: coverage.unknown, color: .secondary)
                } else {
                    Text(loading ? "Checking coverage…" : "Unknown · No matching report")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            if let coverage {
                let total = coverage.executed + coverage.missed + coverage.unknown
                GeometryReader { bounds in
                    let unit = bounds.size.width / CGFloat(max(1, total))
                    HStack(spacing: 0) {
                        executed.frame(width: unit * CGFloat(coverage.executed))
                        warning.frame(width: unit * CGFloat(coverage.missed))
                        Color.secondary.opacity(0.25)
                    }.clipShape(Capsule())
                }.frame(height: studio.compact ? 4 : 6).accessibilityHidden(true)
                if coverage.missed > 0 { missedRow(coverage) }
            }
        }
        .help("Executed lines ran during tests. Missed lines recorded zero hits. Unknown lines have no measurement.")
    }

    private func metric(_ label: String, count: Int, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(count)").fontWeight(.medium).monospacedDigit()
            Text(label).foregroundStyle(.secondary)
        }.font(.callout).accessibilityElement(children: .combine)
    }

    @ViewBuilder private func missedRow(_ coverage: PatchCoverage) -> some View {
        let misses = files.flatMap { file in (coverage.missedLines[file.path] ?? []).map { (file, $0) } }
        if let (file, line) = misses.indices.contains(missedIndex) ? misses[missedIndex] : misses.first {
            HStack(spacing: 6) {
                Button { inspect(file, line) } label: {
                    HStack(spacing: 5) {
                        Text("Missed").fontWeight(.medium).foregroundStyle(warning).fixedSize()
                        Text(verbatim: file.path).lineLimit(1).truncationMode(.middle).monospaced()
                        Text(verbatim: "L\(line)").monospacedDigit().fixedSize()
                        Image(systemName: "arrow.up.right").imageScale(.small)
                    }
                }.buttonStyle(.plain).foregroundStyle(accent).help(file.path)
                Spacer(minLength: 0)
                if misses.count > 1 {
                    IconButton(title: "Previous missed line", systemImage: "chevron.left", size: 22) {
                        missedIndex -= 1
                    }.disabled(missedIndex == 0)
                    PageCount(index: missedIndex, count: misses.count)
                    IconButton(title: "Next missed line", systemImage: "chevron.right", size: 22) {
                        missedIndex += 1
                    }.disabled(missedIndex + 1 >= misses.count)
                }
            }.font(.callout)
        }
    }

    @ViewBuilder private func sectionRow(_ section: EvidenceSection, files: [ChangedFile]) -> some View {
        let open = expanded.contains(section)
        Button {
            if open { expanded.remove(section) } else { expanded.insert(section) }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: open ? "chevron.down" : "chevron.right")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).frame(width: 10)
                Image(systemName: section.icon).foregroundStyle(accent).frame(width: 16)
                Text(section.rawValue).fontWeight(.medium)
                Text(files.count == 1 ? "1 file" : "\(files.count) files").foregroundStyle(.secondary)
                Spacer()
                Changes(files: files)
            }.frame(minHeight: studio.compact ? 31 : 38).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityValue(open ? "Expanded" : "Collapsed")
        if open {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(files) { file in
                    let rows = EvidenceHunk.hunks(in: file)
                    ForEach(rows.indices, id: \.self) { index in
                        let row = rows[index]
                        Button { inspect(file, row.line) } label: {
                            HStack(spacing: 6) {
                                Text(verbatim: (file.path as NSString).lastPathComponent)
                                    .truncationMode(.middle).foregroundStyle(accent).layoutPriority(1)
                                if let line = row.line {
                                    Text("L\(line)").monospacedDigit().foregroundStyle(accent).fixedSize()
                                }
                                Text(verbatim: row.title).foregroundStyle(.secondary)
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.up.right").imageScale(.small).foregroundStyle(.secondary)
                            }.font(.callout).lineLimit(1).frame(minHeight: studio.compact ? 25 : 30).contentShape(Rectangle())
                        }.buttonStyle(.plain).help(file.path)
                    }
                }
            }.padding(.leading, 19).padding(.bottom, 7)
        }
    }
}
