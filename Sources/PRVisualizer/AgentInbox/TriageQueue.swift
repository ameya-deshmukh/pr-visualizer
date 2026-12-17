import Foundation
import PRCore

enum InboxSplit: String, CaseIterable {
    case review = "Review", waiting = "Waiting", snoozed = "Snoozed", all = "All"
}

enum ReviewMark: Equatable {
    case sending, sent(ReviewVerdict), uncertain, rejected(String)

    var needsAttention: Bool {
        switch self {
        case .uncertain, .rejected: true
        default: false
        }
    }
}

struct InboxItem: Identifiable {
    let pull: PullRequest
    let facts: InboxFacts?
    let parent: Int?
    let stale: Bool
    let brief: AgentBrief?
    var id: String { pull.id }
    var revision: String { id + "@" + pull.headSHA }
    var evidenceKey: String { revision + ":" + (facts?.baseSHA ?? "") }
    var agent: String { brief?.agent ?? "Unattributed" }
    var ci: String {
        switch facts?.checks {
        case "SUCCESS": "Passed"
        case "ERROR", "FAILURE": "Failed"
        case "PENDING", "EXPECTED": "Running"
        default: "Unknown"
        }
    }

    var waiting: String? {
        if let parent { return "Depends on #\(parent)" }
        if pull.isDraft { return "Draft" }
        if ci == "Running" { return "In CI" }
        if facts?.decision == "CHANGES_REQUESTED" { return "Changes requested" }
        return nil
    }
}

struct ReviewRisk: Equatable {
    enum Level: String, CaseIterable { case elevated = "Elevated", standard = "Standard", unknown = "Unknown" }
    let level: Level
    let reason: String
    let incomplete: Bool

    init(_ facts: InboxFacts?, files: [ChangedFile]? = nil) {
        let paths = files?.map { $0.path.lowercased() } ?? []
        incomplete = files == nil || facts?.fileCount != files?.count ||
            files?.contains { $0.patch == nil || $0.addedLines.count != $0.additions } == true
        if let path = paths.first(where: { $0.contains(/auth|permission|secret|payment|billing|credential|token/) }) {
            level = .elevated
            reason = "Sensitive path · " + (path as NSString).lastPathComponent
        } else if paths.contains(where: { $0.contains(/migration|schema|\.sql$|\.github\/workflows\//) }) {
            level = .elevated
            reason = "Schema or workflow"
        } else if files?.contains(where: { file in
            file.patch?.split(separator: "\n").contains { line in
                line.hasPrefix("+") && line.contains(/\.push\(|\.post\(|\.put\(|httpMethod.*(PUT|DELETE|POST|PATCH)/)
            } == true
        }) == true {
            level = .elevated
            reason = "External write"
        } else if let facts, facts.fileCount >= 10 || facts.additions >= 400 || facts.deletions >= 400 - max(0, facts.additions) {
            level = .elevated
            reason = "Broad change"
        } else if incomplete {
            level = .unknown
            reason = files == nil ? "Awaiting patch" : "Incomplete diff"
        } else {
            level = .standard
            reason = "No priority rule matched"
        }
    }
}

struct TriageQueue {
    private(set) var items: [InboxItem] = []
    private(set) var arrivals = Set<String>()
    private(set) var selectedID: String?
    var split = InboxSplit.review
    var query = ""
    var repository: String?
    var agent: String?
    var ci: String?
    var risk: ReviewRisk.Level?
    var risks: [String: ReviewRisk] = [:]
    var marks: [String: ReviewMark] = [:]
    var returned = Set<String>()
    var snoozes: [String: Date] = [:]

    var selected: InboxItem? { items.first { $0.id == selectedID } }
    var attention: [InboxItem] { items.filter { marks[$0.revision]?.needsAttention == true } }
    var visible: [InboxItem] { rows(in: split) }

    func priority(_ item: InboxItem) -> ReviewRisk {
        if let risk = risks[item.evidenceKey] { return risk }
        return ReviewRisk(item.facts)
    }

    func section(_ item: InboxItem) -> InboxSplit {
        if snoozes[item.revision] != nil, marks[item.revision]?.needsAttention != true,
           marks[item.revision] != .sending { return .snoozed }
        if let mark = marks[item.revision] {
            switch mark {
            case .sending, .sent(.approve): return .all
            case .sent: return .waiting
            case .uncertain, .rejected: return .review
            }
        }
        if returned.contains(item.id), item.parent == nil, !item.pull.isDraft, item.ci != "Running" {
            return .review
        }
        return item.waiting == nil ? .review : .waiting
    }

    func rows(in group: InboxSplit) -> [InboxItem] {
        items.filter { item in
            !arrivals.contains(item.id) && (group == .all || group == section(item)) &&
            (repository == nil || repository == item.pull.repository) && (agent == nil || agent == item.agent) &&
            (ci == nil || ci == item.ci) && (risk == nil || risk == priority(item).level) &&
            (query.isEmpty || [item.id, item.pull.title, item.pull.author, item.agent, item.pull.head,
                               item.brief?.change ?? ""].contains { $0.localizedCaseInsensitiveContains(query) })
        }
    }

    mutating func replace(_ snapshot: InboxSnapshot, samples: [String: AgentBrief] = [:]) {
        let previous = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($0.element.id, $0.offset) })
        let heads = Dictionary(grouping: snapshot.pulls) { $0.repository + ":" + $0.head }
        let refreshed = snapshot.pulls.map { pull in
            let parents = heads[pull.repository + ":" + pull.base] ?? []
            return InboxItem(pull: pull, facts: snapshot.facts[pull.id],
                             parent: parents.count == 1 && parents[0].id != pull.id ? parents[0].number : nil,
                             stale: snapshot.staleRepositories.contains(pull.repository), brief: samples[pull.id] ?? AgentBrief.read(pull))
        }
        let ids = Set(refreshed.map(\.id))
        arrivals.formIntersection(ids)
        if !previous.isEmpty, selectedID != nil { arrivals.formUnion(ids.subtracting(previous.keys)) }
        items = refreshed.sorted {
            if let a = previous[$0.id], let b = previous[$1.id] { return a < b }
            if previous[$0.id] != nil { return true }
            if previous[$1.id] != nil { return false }
            if returned.contains($0.id) != returned.contains($1.id) { return returned.contains($0.id) }
            return $0.pull.updatedAt < $1.pull.updatedAt
        }
        let live = Set(items.map(\.evidenceKey))
        risks = risks.filter { live.contains($0.key) }
        if items.isEmpty { arrivals.removeAll() }
        if selected == nil {
            if previous.isEmpty, split == .review, !filtered, visible.isEmpty, !rows(in: .waiting).isEmpty {
                split = .waiting
            }
            selectFirst()
        }
    }

    mutating func reflectReady(_ open: PullRequest) {
        guard !open.isDraft, let i = items.firstIndex(where: { open.sameContent(as: $0.pull) }) else { return }
        let old = items[i]
        items[i] = InboxItem(pull: open, facts: old.facts, parent: old.parent, stale: old.stale, brief: old.brief)
        if selectedID == open.id, split == .waiting { split = section(items[i]) }
    }

    mutating func revealArrivals() {
        let arriving = items.first { arrivals.contains($0.id) }
        arrivals.removeAll()
        if let arriving { show(arriving) }
    }

    mutating func show(_ item: InboxItem) {
        arrivals.remove(item.id)
        query = ""
        agent = nil
        repository = nil
        ci = nil
        risk = nil
        split = section(item)
        selectedID = item.id
    }

    mutating func selectFirst() { selectedID = visible.first?.id }
    mutating func select(_ item: InboxItem) { selectedID = item.id }

    mutating func move(_ offset: Int) {
        let rows = visible
        guard let index = rows.firstIndex(where: { $0.id == selectedID }) else { selectFirst(); return }
        if rows.indices.contains(index + offset) { select(rows[index + offset]) }
    }

    mutating func expireSnoozes(at date: Date) {
        let before = snoozes.count
        snoozes = snoozes.filter { $0.value > date }
        guard before != snoozes.count else { return }
        if let selected {
            if split == .snoozed && section(selected) != .snoozed { selectFirst() }
        } else { selectFirst() }
    }

    mutating func advance(_ mark: ReviewMark? = nil, snooze: Date? = nil) {
        guard let item = selected else { return }
        let rows = visible
        let index = rows.firstIndex { $0.id == item.id } ?? -1
        if let mark { marks[item.revision] = mark }
        snoozes[item.revision] = snooze
        let next = rows.indices.contains(index + 1) ? rows[index + 1] : rows.first { $0.id != item.id }
        selectedID = next?.id
    }
}
