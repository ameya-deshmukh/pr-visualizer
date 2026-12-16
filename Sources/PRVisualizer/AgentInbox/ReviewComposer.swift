import PRCore
import SwiftUI

struct ReviewEditor {
    private let initial: ReviewDraft
    var reason: ReviewReason?
    var note: String
    private(set) var submitted = false

    init(_ draft: ReviewDraft) {
        initial = draft
        reason = draft.reason
        note = draft.note
    }

    var preview: ReviewDraft {
        ReviewDraft(pull: initial.pull, baseSHA: initial.baseSHA, account: initial.account,
                    verdict: initial.verdict, note: note, reason: reason, agent: initial.agent)
    }

    var action: String {
        switch initial.event {
        case "APPROVE": "Approve PR"
        case "REQUEST_CHANGES": "Request changes"
        default: "Post comment"
        }
    }

    func issue(stillCurrent: Bool) -> String? {
        guard stillCurrent else { return "The review changed. Reopen the latest revision before sending." }
        return preview.issue
    }

    mutating func confirm(stillCurrent: Bool) -> ReviewDraft? {
        guard !submitted, issue(stillCurrent: stillCurrent) == nil else { return nil }
        submitted = true
        return preview
    }
}
