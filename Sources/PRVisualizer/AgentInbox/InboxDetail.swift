import PRCore
import SwiftUI

enum BriefState: Equatable {
    case absent, mismatched, checking(AgentBrief), cited(AgentBrief)

    init(_ brief: AgentBrief?, files: [ChangedFile]?) {
        guard let brief else { self = .absent; return }
        guard let files else { self = .checking(brief); return }
        self = brief.matches(files) ? .cited(brief) : .mismatched
    }
}

struct InboxDetail: View {
    let session: AgentSession
    let item: InboxItem
    @Bindable var workspace: Workspace
    @Binding var expanded: Bool
    let focusEvidence: Int
    let inspect: (ChangedFile, Int?) -> Void
    let tutor: () -> Void
    let visualize: () -> Void
    let open: () -> Void
    let markReady: () -> Void
    @State private var report: ReviewReadiness?
    @State private var inspecting = false
    @State private var independent = false
    @FocusState private var atEvidence: Bool
    @Environment(\.studio) private var studio

    private var accent: Color { studio.accent }
    private var warning: Color { StudioAccent.orange.color(dark: studio.dark) }
    private var pull: PullRequest { item.pull }
    private var analysis: IndependentBrief? { session.analysis[session.analysisKey(item, workspace.harness)] }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: studio.compact ? 12 : 18) {
                    heading
                    if needsAction {
                        ReviewStatusCard(pull: pull, report: report, fallback: item.facts, loading: inspecting,
                                         parent: item.parent, visitParent: visitParent,
                                         markReady: session.canPrepare(item, in: workspace) ? markReady : nil)
                    }
                    Divider()
                    brief
                    if let error = session.detailError {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(warning)
                    }
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        if let files = session.files {
                            EvidenceWalkthrough(files: files, coverage: session.coverage[item.evidenceKey],
                                                loading: session.measuring == item.evidenceKey, inspect: inspect)
                            if let error = session.measurementError {
                                Text(verbatim: error).font(.callout).foregroundStyle(.secondary)
                            }
                        } else {
                            HStack {
                                Text("Coverage").fontWeight(.semibold)
                                Spacer()
                                Text(item.stale || session.detailError != nil ? "Unknown · Patch unavailable" : "Checking patch…")
                                    .font(.callout).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .focusable().focused($atEvidence).id("evidence")
                    if session.source != nil { independentControls }
                }
                .frame(maxWidth: expanded ? 1280 : 920, alignment: .leading)
                .padding(.horizontal, studio.compact ? 18 : 26).padding(.vertical, studio.compact ? 14 : 22)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: focusEvidence) {
                atEvidence = true
                reader.scrollTo("evidence", anchor: .top)
            }
            .onChange(of: session.analyzing) { _, new in
                if new == nil, analysis != nil { independent = true }
            }
        }
        .font(.system(size: 13))
        .clipShape(.rect(cornerRadius: 20)).studioPanel(cornerRadius: 20)
        .task(id: Inspection(date: session.updated, draft: pull.isDraft, visible: needsAction)) {
            report = nil
            inspecting = false
            guard needsAction, let facts = item.facts, let client = session.client,
                  session.retryAfter == nil else { return }
            inspecting = true
            let value = try? await client.readiness(for: pull, baseSHA: facts.baseSHA, account: session.account)
            guard !Task.isCancelled else { return }
            inspecting = false
            report = value
        }
    }

    private struct Inspection: Equatable {
        let date: Date?
        let draft, visible: Bool
    }

    private var needsAction: Bool {
        guard !item.stale, session.source != nil else { return false }
        return pull.isDraft || item.parent != nil || item.ci == "Failed" || item.ci == "Running" ||
            item.facts?.mergeState == "BLOCKED" || item.facts?.decision == "REVIEW_REQUIRED" ||
            item.facts?.decision == "CHANGES_REQUESTED"
    }

    private func visitParent() {
        guard let parent = item.parent, let match = session.queue.items.first(where: {
            $0.pull.repository == pull.repository && $0.pull.number == parent && $0.pull.head == pull.base
        }) else { return }
        session.queue.show(match)
    }

    private var heading: some View {
        let priority = session.queue.priority(item)
        return VStack(alignment: .leading, spacing: studio.compact ? 7 : 10) {
            HStack(spacing: 10) {
                if let url = pull.url, session.source != nil {
                    Link(destination: url) {
                        HStack(spacing: 4) {
                            repository
                            Image(systemName: "arrow.up.right").imageScale(.small)
                        }
                    }.foregroundStyle(accent).help("Open \(pull.id) on GitHub")
                } else { repository.foregroundStyle(.secondary) }
                Text(verbatim: String(pull.headSHA.prefix(8))).font(.caption.monospaced()).fixedSize().foregroundStyle(.secondary)
                Spacer(minLength: 0)
                InboxAction(title: "Tutor", command: .tutor, action: tutor)
                InboxAction(title: "Visualize", command: .visualize, action: visualize)
                InboxAction(title: "Full review", command: .open, action: open)
                ExpandButton(name: "brief", expanded: expanded) { expanded.toggle() }
            }
            .font(.callout.weight(.semibold))
            Text(verbatim: pull.title).font(.system(size: studio.compact ? 20 : 23, weight: .bold))
                .lineLimit(3).help(pull.title).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { changeStats; checkStats }.fixedSize()
                VStack(alignment: .leading, spacing: 6) { changeStats; checkStats }
            }
            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing: 8) {
                Label(priority.level.rawValue + " risk", systemImage: "flag")
                    .foregroundStyle(priority.level == .elevated ? warning : accent).fontWeight(.semibold).fixedSize()
                Text(verbatim: priority.reason).lineLimit(1).truncationMode(.middle).help(priority.reason)
                if priority.incomplete && priority.level == .elevated { Text("· Incomplete diff") }
                Spacer(minLength: 0)
                if let parent = item.parent, !needsAction { Text("Depends on #\(parent)") }
            }
            .font(.callout).foregroundStyle(.secondary)
            .help("Local rules inspect size, file paths and possible writes. Standard risk still needs human review.")
            if let mission = session.mission {
                Label(mission, systemImage: "lock").font(.callout).foregroundStyle(.secondary).lineLimit(1).help(mission)
            }
            if item.stale {
                Label("Offline copy. Refresh before reviewing.", systemImage: "wifi.slash").foregroundStyle(warning)
            } else if let wake = session.queue.snoozes[item.revision] {
                Label("Snoozed until \(wake.formatted())", systemImage: "moon").foregroundStyle(.secondary)
            }
        }
    }

    private var repository: some View {
        HStack(spacing: 5) {
            Text(verbatim: pull.repository).lineLimit(1).truncationMode(.middle)
            Text(verbatim: "#\(pull.number)").fixedSize()
        }
    }

    private var changeStats: some View {
        HStack(spacing: 12) {
            Text(verbatim: "@\(pull.author)").fontWeight(.medium).truncationMode(.middle).help(pull.author)
            if let facts = item.facts {
                Text(verbatim: "\(facts.fileCount) \(facts.fileCount == 1 ? "file" : "files")  +\(facts.additions)  −\(facts.deletions)")
                    .monospacedDigit().fixedSize()
            }
            if pull.isDraft && !needsAction { Text("Draft").fontWeight(.semibold) }
        }
    }

    @ViewBuilder private var checkStats: some View {
        if let facts = item.facts {
            HStack(spacing: 12) {
                if !needsAction {
                    InboxChecks(item: item)
                    if let unresolved = facts.unresolved { Text("\(unresolved) unresolved") }
                    else { Text("Threads unknown") }
                }
                if facts.mergeState == "DIRTY" { Text("Conflicts").foregroundStyle(warning) }
            }
        } else { Text("Checks and review details unavailable") }
    }

    @ViewBuilder private var brief: some View {
        let state = BriefState(item.brief, files: session.files)
        VStack(alignment: .leading, spacing: studio.compact ? 9 : 13) {
            if analysis != nil {
                Picker("Brief", selection: $independent) {
                    Text("Author").tag(false)
                    Text("Independent · \(workspace.harness.name)").tag(true)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            if independent, let result = analysis {
                claims(result.change, result.risk, source: workspace.harness.name)
                Text("Test gap").bold() + Text(verbatim: "  " + result.gap)
                InboxCitations(links: result.evidence, files: session.files ?? [], inspect: inspect)
            } else {
                switch state {
                case .absent:
                    Label("No current agent brief", systemImage: "text.alignleft").font(.headline)
                    Text("The author omitted a brief or it doesn’t match this revision. Inspect the patch or request independent analysis.")
                        .foregroundStyle(.secondary)
                case .mismatched:
                    Label("Couldn’t verify the cited lines in this patch.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(warning)
                case .checking(let author), .cited(let author):
                    claims(author.change, author.risk, source: "Author brief · \(author.agent)")
                    if case .cited = state {
                        InboxCitations(links: author.evidence, files: session.files ?? [], inspect: inspect)
                    }
                    else {
                        Text(item.stale || session.detailError != nil ? "Citations unverified" : "Checking cited lines…")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func claims(_ change: String, _ risk: String, source: String) -> some View {
        VStack(alignment: .leading, spacing: studio.compact ? 4 : 6) {
            HStack {
                Text("What changed").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(verbatim: source).font(.callout).foregroundStyle(.secondary)
            }
            Text(verbatim: change).textSelection(.enabled)
            HStack(spacing: 6) {
                Text("What could break").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
                Image(systemName: "exclamationmark.triangle").font(.callout).foregroundStyle(warning).accessibilityHidden(true)
            }
            .padding(.top, studio.compact ? 5 : 8)
            Text(verbatim: risk).textSelection(.enabled)
        }
        .font(.system(size: studio.compact ? 13 : 14)).lineSpacing(studio.compact ? 1 : 3)
    }

    private var independentControls: some View {
        VStack(alignment: .leading, spacing: 7) {
            Divider().padding(.bottom, 4)
            Text("Analysis sends the title, description, file names and patch excerpts to \(workspace.harness.name) through your CLI. Usage limits apply.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Picker("Provider", selection: $workspace.harness) {
                    ForEach(Harness.allCases, id: \.self) { Text(verbatim: $0.name).tag($0) }
                }.labelsHidden().fixedSize().disabled(session.analyzing != nil)
                if session.analyzing != nil {
                    Text("Analyzing…").foregroundStyle(.secondary)
                    Button("Cancel") { session.cancelAnalysis() }
                } else if analysis == nil {
                    Button("Analyze independently") { session.analyze(using: workspace.harness) }
                        .disabled(item.stale || session.files?.isEmpty != false)
                } else { Text("Available above").foregroundStyle(.secondary) }
            }
            if let error = session.analysisError {
                Text(verbatim: error).font(.callout).foregroundStyle(warning).textSelection(.enabled)
            }
        }
    }
}

struct InboxCitations: View {
    let links: [PatchReference]
    let files: [ChangedFile]
    let inspect: (ChangedFile, Int?) -> Void
    @Environment(\.studio) private var studio

    var body: some View {
        let column = GridItem(.flexible(), spacing: 16, alignment: .leading)
        LazyVGrid(columns: Array(repeating: column, count: links.count > 1 ? 2 : 1), spacing: 8) {
            ForEach(links, id: \.self) { link in
                if let file = files.first(where: { $0.path == link.path }) {
                    Button { inspect(file, link.line) } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.text")
                            Text(verbatim: file.path).lineLimit(1).truncationMode(.head)
                            Text(verbatim: "L\(link.line)").fontWeight(.medium).fixedSize()
                            Image(systemName: "arrow.up.right").imageScale(.small)
                        }
                    }
                    .buttonStyle(.plain).help(file.path)
                    .accessibilityLabel("\(file.path), line \(link.line)")
                }
            }
        }
        .font(.system(size: 11.5, design: .monospaced)).foregroundStyle(studio.accent)
    }
}
