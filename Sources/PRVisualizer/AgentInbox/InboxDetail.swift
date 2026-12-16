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
    let focusEvidence: Int
    let inspect: (ChangedFile, Int?) -> Void
    let visualize: () -> Void
    let open: () -> Void
    @State private var independent = false
    @FocusState private var atEvidence: Bool
    @Environment(\.colorScheme) private var scheme

    private var accent: Color { VisualMode.sketchbook.accent(in: scheme) }
    private var pull: PullRequest { item.pull }
    private var analysis: IndependentBrief? { session.analysis[session.analysisKey(item, workspace.harness)] }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    heading
                    Divider()
                    brief
                    if let error = session.detailError {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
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
                .padding(.horizontal, 24).padding(.vertical, 20).frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: focusEvidence) {
                atEvidence = true
                reader.scrollTo("evidence", anchor: .top)
            }
            .onChange(of: session.analyzing) { _, new in
                if new == nil, analysis != nil { independent = true }
            }
        }
        .font(.system(size: 13)).background(Color(nsColor: .controlBackgroundColor))
    }

    private var heading: some View {
        let priority = session.queue.priority(item)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                if let url = pull.url, session.source != nil {
                    Link(destination: url) {
                        Text(verbatim: "\(pull.repository)  #\(pull.number) ↗").lineLimit(1).truncationMode(.middle)
                    }.foregroundStyle(accent)
                } else { Text(verbatim: "\(pull.repository)  #\(pull.number)") }
                Text(verbatim: String(pull.headSHA.prefix(8))).monospaced().foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Button("Visualize  V", action: visualize)
                Button("Full review  ↩", action: open)
            }
            .font(.callout.weight(.medium)).controlSize(.small)
            Text(verbatim: pull.title).font(.system(size: 19, weight: .bold)).lineLimit(3).help(pull.title)
            HStack(spacing: 8) {
                Text(verbatim: "@\(pull.author)").lineLimit(1).truncationMode(.middle)
                if let facts = item.facts {
                    Text(verbatim: "\(facts.fileCount) files  +\(facts.additions)  −\(facts.deletions)").monospacedDigit()
                    Text(verbatim: "CI " + item.ci.lowercased()).foregroundStyle(item.ci == "Failed" ? .orange : Color.secondary)
                    if let unresolved = facts.unresolved { Text("\(unresolved) unresolved") }
                    else { Text("Threads unknown") }
                    if facts.mergeState == "DIRTY" { Text("Conflicts").foregroundStyle(.orange) }
                } else { Text("Checks and review details unavailable") }
                if pull.isDraft { Text("Draft").fontWeight(.semibold) }
            }
            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing: 8) {
                Label(priority.level.rawValue + " risk", systemImage: "flag.fill")
                    .foregroundStyle(priority.level == .elevated ? Color.orange : accent).fontWeight(.semibold)
                Text(verbatim: priority.reason).lineLimit(1).truncationMode(.middle)
                if priority.incomplete && priority.level == .elevated { Text("· Incomplete diff") }
                Spacer(minLength: 0)
                if let parent = item.parent { Text("Depends on #\(parent)") }
            }
            .font(.callout).foregroundStyle(.secondary)
            .help("Local rules inspect size, file paths and possible writes. Standard risk still needs human review.")
            if let mission = session.mission {
                Label(mission, systemImage: "lock").font(.callout).foregroundStyle(.secondary).lineLimit(1).help(mission)
            }
            if item.stale {
                Label("Offline copy. Refresh before reviewing.", systemImage: "wifi.slash").foregroundStyle(.orange)
            } else if let wake = session.queue.snoozes[item.revision] {
                Label("Snoozed until \(wake.formatted())", systemImage: "moon").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var brief: some View {
        let state = BriefState(item.brief, files: session.files)
        VStack(alignment: .leading, spacing: 11) {
            if analysis != nil {
                Picker("Brief", selection: $independent) {
                    Text("Author").tag(false)
                    Text("Independent · \(workspace.harness.name)").tag(true)
                }.labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            if independent, let result = analysis {
                claims(result.change, result.risk, source: workspace.harness.name)
                Text("Test gap").bold() + Text(verbatim: "  " + result.gap)
                references(result.evidence)
            } else {
                switch state {
                case .absent:
                    Label("No current agent brief", systemImage: "text.alignleft").font(.headline)
                    Text("The author omitted a brief or it doesn’t match this revision. Inspect the patch or request independent analysis.")
                        .foregroundStyle(.secondary)
                case .mismatched:
                    Label("Couldn’t verify the cited lines in this patch.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                case .checking(let author), .cited(let author):
                    claims(author.change, author.risk, source: "Author brief · \(author.agent)")
                    if case .cited = state { references(author.evidence) }
                    else {
                        Text(item.stale || session.detailError != nil ? "Citations unverified" : "Checking cited lines…")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func claims(_ change: String, _ risk: String, source: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("What changed").fontWeight(.semibold)
                Spacer()
                Text(verbatim: source).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            Text(verbatim: change).lineSpacing(2).textSelection(.enabled)
            Text("What could break").fontWeight(.semibold).padding(.top, 6)
            Text(verbatim: risk).lineSpacing(2).textSelection(.enabled)
        }
    }

    private func references(_ links: [PatchReference]) -> some View {
        HStack(spacing: 14) {
            ForEach(links, id: \.self) { link in
                if let file = session.files?.first(where: { $0.path == link.path }) {
                    Button { inspect(file, link.line) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.text")
                            Text(verbatim: file.path).lineLimit(1).truncationMode(.middle)
                            Text("L\(link.line) ↗").fixedSize()
                        }
                    }.buttonStyle(.plain).help(file.path)
                }
            }
        }.font(.system(size: 12)).foregroundStyle(accent)
    }

    private var independentControls: some View {
        VStack(alignment: .leading, spacing: 7) {
            Divider().padding(.bottom, 4)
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
            Text("Analysis sends the title, description, file names and patch excerpts to \(workspace.harness.name) through your CLI. Usage limits apply.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let error = session.analysisError {
                Text(verbatim: error).font(.callout).foregroundStyle(.orange).textSelection(.enabled)
            }
        }
    }
}
