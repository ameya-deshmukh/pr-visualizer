import Foundation
import PRCore

extension ReviewRecord {
    var revision: String { pullID + "@" + headSHA }
    var link: URL? {
        guard GitHubClient.isValidRepository(repository), number > 0 else { return nil }
        let anchor = reviewID.map { "#pullrequestreview-\($0)" } ?? ""
        return URL(string: "https://github.com/\(repository)/pull/\(number)\(anchor)")
    }
}

extension AgentSession {
    func draft(_ verdict: ReviewVerdict) -> ReviewDraft? {
        guard reviews != nil, let item = current, !item.stale, let facts = item.facts,
              queue.marks[item.revision] != .sending, queue.marks[item.revision] != .uncertain else { return nil }
        if let previous = failed[item.revision], previous.verdict == verdict, previous.baseSHA == facts.baseSHA,
           previous.pull == item.pull { return previous }
        return ReviewDraft(pull: item.pull, baseSHA: facts.baseSHA, account: account,
                           verdict: verdict, note: "", agent: item.brief?.agent)
    }

    func isCurrent(_ preview: ReviewDraft) -> Bool {
        guard let expected = draft(preview.verdict) else { return false }
        let pull = preview.pull
        return expected.account == preview.account && expected.baseSHA == preview.baseSHA &&
            expected.pull.id == pull.id && expected.pull.headSHA == pull.headSHA &&
            expected.pull.author == pull.author && expected.pull.isDraft == pull.isDraft &&
            expected.pull.head == pull.head && expected.pull.base == pull.base && expected.pull.title == pull.title
    }

    func confirm(_ preview: ReviewDraft) {
        guard let reviews, let item = current, preview.issue == nil, isCurrent(preview) else {
            notice = "The review changed. Check the current revision before sending."
            return
        }
        let key = item.revision
        let wasSnoozed = queue.snoozes[key] != nil
        queue.advance(.sending)
        notice = "Sending \(preview.event == "COMMENT" ? "comment" : "review") on #\(item.pull.number)…"
        ledgerGeneration += 1
        submissions[key] = Task {
            defer { submissions[key] = nil }
            if wasSnoozed {
                do { try await snoozes.set(nil, for: item.pull, account: account) }
                catch { notice = error.localizedDescription }
            }
            do {
                try Task.checkCancellation()
                let record = try await reviews.submit(preview)
                try Task.checkCancellation()
                ledgerGeneration += 1
                failed[key] = nil
                queue.marks[key] = nil
                restore([record] + history.filter { $0.id != record.id })
                if record.reviewID == nil {
                    notice = "Review of #\(item.pull.number) unconfirmed. Check activity before retrying."
                } else if record.deliveryIssue {
                    notice = "Review posted. Local feedback delivery will retry on refresh."
                } else {
                    notice = "Posted \(preview.event == "COMMENT" ? "comment" : "review") on #\(item.pull.number)."
                }
            } catch {
                guard !Task.isCancelled else { return }
                ledgerGeneration += 1
                failed[key] = preview
                queue.marks[key] = .rejected(error.localizedDescription)
                notice = "Couldn’t post on #\(item.pull.number). Check the review in Activity."
            }
        }
    }

    func restore(_ records: [ReviewRecord]) {
        history = records
        for (key, group) in Dictionary(grouping: records, by: \.revision) {
            guard let latest = group.first, queue.marks[key] != .sending else { continue }
            if case .rejected = queue.marks[key] { continue }
            queue.marks[key] = latest.reviewID == nil ? .uncertain : .sent(latest.verdict)
        }
    }

    func reconcile() {
        guard let reviews, reconciliation == nil else { return }
        let generation = ledgerGeneration
        reconciliation = Task {
            defer { reconciliation = nil }
            do {
                let result = try await reviews.reconcile(account: account, repositories: repositories)
                if !Task.isCancelled, generation == ledgerGeneration { restore(result) }
            } catch {
                if !Task.isCancelled { notice = error.localizedDescription }
            }
        }
    }

    func clearAfterCheckingGitHub(_ record: ReviewRecord) async {
        guard let reviews, record.reviewID == nil,
              history.contains(where: { $0.id == record.id && $0.reviewID == nil }) else { return }
        do {
            try await reviews.dismissUnconfirmed(record)
            ledgerGeneration += 1
            queue.marks[record.revision] = nil
            restore(history.filter { $0.id != record.id })
            notice = "Cleared locally. A new review requires a new confirmation."
        } catch {
            notice = error.localizedDescription
        }
    }
}
