import Foundation

package actor ReviewService {
    private let github: GitHubClient
    private let post: ReviewTransport.Post
    private let outbox: ReviewOutbox
    private var journal: ReviewJournal?
    private var active = Set<String>()
    private static let busy = GitHubFailure("A review is already in progress or unconfirmed. Check GitHub first.")

    package init(source: GitHubSource) {
        self.init(github: GitHubClient(source: source),
                  directory: URL.applicationSupportDirectory.appending(path: "PR Visualizer/Feedback"),
                  post: ReviewTransport.post(using: source))
    }

    init(github: GitHubClient, directory: URL, post: @escaping ReviewTransport.Post) {
        self.github = github
        self.post = post
        outbox = ReviewOutbox(directory: directory)
    }

    private func store() throws -> ReviewJournal {
        if let journal { return journal }
        let opened = try ReviewJournal(directory: outbox.directory)
        journal = opened
        return opened
    }

    package func routing(for draft: ReviewDraft) throws -> ReviewRouting? {
        try outbox.routing(for: draft)
    }

    /// Called only on explicit confirmation of this draft's public preview.
    @discardableResult
    package func submit(_ draft: ReviewDraft) async throws -> ReviewRecord {
        if let issue = draft.issue { throw GitHubFailure(issue) }
        let transaction = try ReviewTransaction(draft, routing: routing(for: draft))
        let record = transaction.record
        guard active.insert(record.key).inserted else { throw Self.busy }
        defer { active.remove(record.key) }
        let db = try store()
        let previous = try db.entries(account: draft.account, repositories: [draft.pull.repository])
        guard !previous.contains(where: { $0.record.key == record.key && $0.record.reviewID == nil }) else {
            throw Self.busy
        }
        guard try await transaction.findReceipt(using: github) == nil else {
            throw GitHubFailure("An identical review already exists for this revision. Check GitHub.")
        }
        try await draft.verify(using: github)
        try db.begin(transaction)
        let receipt: Int
        do {
            let data = try await post(transaction.path, draft.payload)
            guard !Task.isCancelled else { return record }
            receipt = try transaction.receiptID(data)
        } catch let rejection as GitHubFailure {
            guard !Task.isCancelled else { return record }
            try db.discard(record)
            throw rejection
        } catch {
            return await recover(transaction, in: db)
        }
        return complete(transaction, in: db, receipt: receipt)
    }

    package func history(account: String, repositories: [String]) throws -> [ReviewRecord] {
        try store().entries(account: account, repositories: repositories).map(\.record)
    }

    package func reconcile(account: String, repositories: [String]) async throws -> [ReviewRecord] {
        let db = try store()
        var records: [ReviewRecord] = []
        for transaction in try db.entries(account: account, repositories: repositories) {
            try Task.checkCancellation()
            let record = transaction.record
            if record.reviewID != nil {
                records.append(outbox.deliver(record))
            } else if active.insert(record.key).inserted {
                defer { active.remove(record.key) }
                records.append(await recover(transaction, in: db))
            }
        }
        return records
    }

    package func dismissUnconfirmed(_ record: ReviewRecord) throws {
        guard record.reviewID == nil, !active.contains(record.key) else { throw Self.busy }
        try store().discard(record)
    }

    private func recover(_ transaction: ReviewTransaction, in db: ReviewJournal) async -> ReviewRecord {
        do {
            guard !Task.isCancelled, let id = try await transaction.findReceipt(using: github),
                  !Task.isCancelled else { return transaction.record }
            return complete(transaction, in: db, receipt: id)
        } catch {
            // A failed read leaves the durable operation unconfirmed. Only the human may clear it.
            return transaction.record
        }
    }

    private func complete(_ transaction: ReviewTransaction, in db: ReviewJournal, receipt: Int) -> ReviewRecord {
        do {
            return try outbox.deliver(db.confirm(transaction, reviewID: receipt))
        } catch {
            var pending = transaction.record
            pending.deliveryIssue = true
            return pending
        }
    }
}
