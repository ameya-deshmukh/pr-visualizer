import Foundation

struct ReviewOutbox: Sendable {
    let directory: URL

    func routing(for draft: ReviewDraft) throws -> ReviewRouting? {
        if let issue = draft.identityIssue { throw GitHubFailure(issue) }
        let route = directory.appending(path: "routes")
            .appending(path: draft.account.lowercased()).appending(path: draft.pull.repository.lowercased())
            .appending(path: "\(draft.pull.number)-\(draft.pull.headSHA).json")
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: route.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  let bytes = attributes[.size] as? Int, bytes <= 16 * 1024 else { throw GitHubFailure.changed }
            return try JSONDecoder().decode(ReviewRouting.self, from: Data(contentsOf: route))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        } catch {
            throw GitHubFailure("Check the private routing file for this revision. No review was sent.")
        }
    }

    // The journal is authoritative. A failed export can be retried without sending another review.
    func deliver(_ record: ReviewRecord) -> ReviewRecord {
        guard let id = record.reviewID else { return record }
        var result = record
        result.deliveryIssue = false
        do {
            let files = FileManager.default
            let outbox = directory.appending(path: "outbox")
            let acknowledgements = directory.appending(path: "ack")
            for folder in [outbox, acknowledgements] {
                try files.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
                guard try files.attributesOfItem(atPath: folder.path)[.type] as? FileAttributeType == .typeDirectory else {
                    throw GitHubFailure.changed
                }
            }
            let destination = outbox.appending(path: "\(id).json")
            let acknowledged = acknowledgements.appending(path: String(id))
            if files.fileExists(atPath: acknowledged.path) {
                if files.fileExists(atPath: destination.path) { try files.removeItem(at: destination) }
            } else if !files.fileExists(atPath: destination.path) {
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                let temporary = directory.appending(path: UUID().uuidString)
                guard try files.createFile(atPath: temporary.path, contents: encoder.encode(result),
                                           attributes: [.posixPermissions: 0o600]) else { throw GitHubFailure.changed }
                defer { try? files.removeItem(at: temporary) }
                try files.moveItem(at: temporary, to: destination)
            }
        } catch {
            result.deliveryIssue = true
        }
        return result
    }
}
