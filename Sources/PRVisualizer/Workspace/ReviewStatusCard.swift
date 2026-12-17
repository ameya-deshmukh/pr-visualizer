import PRCore
import SwiftUI

extension ReviewReadiness {
    var headline: String? {
        if let job = checks.first(where: { $0.isRequired == true && $0.result != .passed }) {
            if job.result == .failed { return "Check failed" }
            if job.result == .pending { return "Checks running" }
        }
        switch facts.decision {
        case "REVIEW_REQUIRED": return "Needs approval"
        case "CHANGES_REQUESTED": return "Needs changes"
        default: return nil
        }
    }
}

struct ReviewStatusCard: View {
    let pull: PullRequest
    let report: ReviewReadiness?
    var fallback: InboxFacts?
    var loading = false
    var parent: Int?
    var visitParent: (() -> Void)?
    var markReady: (() -> Void)?
    @State private var expanded = false
    @Environment(\.studio) private var studio

    private var facts: InboxFacts? { report?.facts ?? fallback }
    private var jobs: [ReviewReadiness.Check] { report?.checks.filter { $0.result != .passed } ?? [] }
    private var amber: Color { StudioAccent.orange.color(dark: studio.dark) }
    private var rose: Color { StudioAccent.rose.color(dark: studio.dark) }

    var body: some View {
        VStack(spacing: 0) {
            if pull.isDraft {
                row("circle.dashed", "Review status", "Mark ready to request reviews from code owners.", "Draft", .secondary)
            }
            if let parent {
                if pull.isDraft { Divider() }
                row("arrow.triangle.branch", "Depends on #\(parent)", "This PR targets another open branch.", "Stacked", amber)
            }
            if let first = jobs.first {
                if pull.isDraft || parent != nil { Divider() }
                let failed = first.result == .failed
                let state = failed ? "Failed" : first.result == .pending ? "Running" : "Unknown"
                let role = first.isRequired.map { $0 ? "Required check" : "Optional check" } ?? "Check"
                let detail = first.detail?.split(separator: "\n").first.map(String.init)
                row(failed ? "xmark.circle" : "clock", first.label,
                    jobs.count > 1 ? "\(role) · \(jobs.count - 1) more to inspect" : detail.map { "\(role) · \($0)" } ?? role,
                    state, failed ? rose : amber)
            } else if let checks = facts?.checks {
                if pull.isDraft || parent != nil { Divider() }
                let failed = ["ERROR", "FAILURE"].contains(checks)
                let passed = checks == "SUCCESS"
                row(passed ? "checkmark.circle" : failed ? "xmark.circle" : "clock", "Checks", nil,
                    passed ? "Passed" : failed ? "Failed" : "Pending", passed ? studio.accent : failed ? rose : amber)
            }
            if let decision = facts?.decision, ["APPROVED", "REVIEW_REQUIRED", "CHANGES_REQUESTED"].contains(decision) {
                if pull.isDraft || parent != nil || facts?.checks != nil { Divider() }
                let reviewers = report?.reviewers.map { "@\($0)" }.joined(separator: ", ") ?? ""
                let approved = decision == "APPROVED"
                let changes = decision == "CHANGES_REQUESTED"
                row("person.2", approved ? "Review" : changes ? "Changes requested" : "Approval required",
                    reviewers.isEmpty ? nil : "Requested from " + reviewers,
                    approved ? "Approved" : changes ? "Revise" : "Waiting", approved ? studio.accent : amber)
            }
            if let count = facts?.unresolved, count > 0 {
                if pull.isDraft || parent != nil || facts?.checks != nil || facts?.decision != nil { Divider() }
                row("bubble.left", "Unresolved conversations", "Review the open threads on GitHub.", "\(count)", amber)
            }
            if loading {
                ProgressView("Checking GitHub…").controlSize(.small).padding(.vertical, 8)
            } else if report == nil || report?.partial == true ||
                        (facts?.mergeState == "BLOCKED" && report?.headline == nil) {
                Text("Some merge requirements are unknown. Check the rules on GitHub.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 9)
            }
            actions
            if expanded {
                ForEach(Array(jobs.enumerated()), id: \.offset) { _, job in
                    Divider()
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(verbatim: job.label).fontWeight(.semibold)
                            Spacer()
                            if let url = job.link(for: pull) { Link("Open check ↗", destination: url).fixedSize() }
                        }
                        Text(verbatim: (job.isRequired == true ? "Required · " : "") +
                             (job.detail ?? "No failure annotation available. Open the check for details."))
                            .font(.system(.callout, design: .monospaced)).textSelection(.enabled)
                    }.fixedSize(horizontal: false, vertical: true).padding(.vertical, 10)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 3)
        .background(studio.dark ? Color.black.opacity(0.17) : Color.white.opacity(0.65), in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(studio.highContrast ? 0.45 : 0.09)))
    }

    private func row(_ icon: String, _ title: String, _ detail: String?, _ badge: String, _ tint: Color) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon).foregroundStyle(tint).frame(width: 30, height: 30)
                .background(tint.opacity(0.09), in: .rect(cornerRadius: 10)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).fontWeight(.semibold).lineLimit(2).help(title)
                if let detail { Text(verbatim: detail).foregroundStyle(.secondary).font(.callout).lineLimit(2).help(detail) }
            }
            Spacer(minLength: 2)
            Text(verbatim: badge).font(.caption.weight(.semibold)).fixedSize().foregroundStyle(tint)
                .padding(.horizontal, 9).padding(.vertical, 4).background(tint.opacity(0.10), in: Capsule())
        }
        .padding(.vertical, studio.compact ? 7 : 10)
    }

    private var primary: PrimaryActionStyle {
        PrimaryActionStyle(accent: studio.accent, foreground: studio.onAccent)
    }

    private var secondary: PrimaryActionStyle {
        PrimaryActionStyle(accent: .primary.opacity(0.075), foreground: .primary)
    }

    private var actions: some View {
        HStack(spacing: 10) {
            if pull.isDraft, let markReady {
                Button("Mark ready…", systemImage: "arrow.triangle.pull", action: markReady)
                    .buttonStyle(primary).help("Mark ready for review (M)")
            }
            if !jobs.isEmpty {
                Button(expanded ? "Hide details" : jobs.first?.result == .failed ? "Inspect failed check" : "Inspect checks") {
                    expanded.toggle()
                }.buttonStyle(pull.isDraft || expanded ? secondary : primary)
            } else if let url = pull.url, facts?.decision == "REVIEW_REQUIRED" || facts?.decision == "CHANGES_REQUESTED" {
                Link("View reviews ↗", destination: url).buttonStyle(secondary)
            }
            if let parent, let visitParent { Button("Open #\(parent)", action: visitParent).buttonStyle(secondary) }
            Spacer(minLength: 0)
        }.font(.callout).padding(.vertical, 7)
    }
}
