# superagent · Agent Inbox V0

## Product contract

Review a fleet PR from one screen, examine a claim in the existing visualizer, then return a human decision to the agent. The owner selected Mac-only polling, agent-supplied opening briefs, explicit independent analysis, comment reviews for self-authored PRs and exact-head coverage in this repository. Publish the approved note and short reason. Keep private run and delivery information local.

## Review session

A 35/65 split places a stable queue next to the selected change. Show repository, number, reported agent, brief, change size, priority reason, CI and review state. The pane answers **what changed**, **what could break** and **which new lines ran**. A citation opens the relevant patch. The full visualizer retains its own diagrams, follow-ups and explicit merge confirmation.

* Review collects outstanding decisions, returned revisions first and then oldest first. Waiting holds drafts, running checks, stacked dependencies and work returned to its author. Snoozed resurfaces at the chosen time or on revision. All exposes the complete queue and recently reviewed items.
* Filter by repository, agent, CI or risk. Preserve selection while statuses change. Hold arrivals behind a new-items indicator until accepted. Keep attention items reachable without stealing focus.
* Use system typography, 13-point primary text, 11-point metadata, an eight-point spacing rhythm, quiet separators and restrained teal selection. Warm colors call out uncertainty or failure. Keep layout stable at 960 × 620 in both appearances. Respect Reduce Motion and keep local feedback below 100 ms.

| Keys | Action |
| --- | --- |
| J / K, 1–4 | Next / previous and queue selection |
| A, R, C | Positive verdict, needs changes with reason, or comment |
| ⌘Return | Confirm the displayed action on this revision |
| S | Snooze one hour, until tomorrow or until a chosen time |
| E, D, V | Focus evidence, inspect diff or choose a visualization |
| Return, Escape | Open the full review or step back |
| ⌘K, ? | Find commands and learn shortcuts |

Letter shortcuts are inactive in text fields. No single letter sends a review. The composer identifies the account, target revision, GitHub event and public text. Structured reasons cover bugs, missing tests, wrong approach, scope and style. An author comment cannot satisfy an approval requirement.

## Design and failure behavior

1. Extend PRCore for selected-repository sync. Check identity, poll every 30 seconds while active and two minutes while inactive, refresh on activation and honor rate limits. Use conditional REST pages with GraphQL state enrichment. Retain the last successful snapshot when a repository goes offline. Invalidate on account changes.
2. Keep session navigation in PRVisualizer. Store scoped metadata and review transactions locally. Never store patches, credentials outside Keychain, model prompts or model outputs in the inbox. The opening brief must match the PR head. Untrusted statements and inferred risks carry a source and links into the evidence.
3. On explicit independent analysis, request structured evidence from the selected CLI, bound inputs, restrict tools, reject invented citations and reuse only the same revision, provider and prompt in memory. Missing input, unavailable analysis or a truncated diff must remain visible.
4. Keep the regular build gate. Add separate read-only head coverage to the pilot CI. Only join matching line counts from that exact head. Show executed, missed and unknown separately. Unavailable measurements do not imply zero coverage.
5. Stage a review against the exact head and base. Recheck author and reviewer identity before submission. Advance once on confirmation. Separate queued, confirmed, refused and uncertain states. Preserve a path back to failed items and use read-only reconciliation after interruption or restart. Never replay an uncertain write automatically.
6. Only a confirmed review emits a private, deduplicated event. Local consumers acknowledge the review ID. A feedback delivery failure must never cause another GitHub review. The existing merge action remains separate and human-confirmed.

## Workstreams and gates

| Owner | First deliverable | Acceptance |
| --- | --- | --- |
| Sync | Snapshot and connection lifecycle | Pagination, conditional reads, stale results, isolation and backoff |
| Inbox | Stable list, focus, shortcuts and filters | Keyboard-only triage and both appearances |
| Comprehension | Brief, risk, independent evidence | Stale and invalid citations rejected, no implicit model calls |
| Reviews | Exact-head review and private feedback | Correct event, no duplicates, restart recovery |
| Understanding | Hunk grouping, exact-head CI and line join | Measured and unavailable fixtures stay distinct |
| Integration | Connect the workflows and pilot the stack | Clean build, tests, packaging, latency evidence and human trial |

Integrate shared contracts first, then read-only browsing, comprehension, coverage and human-confirmed reviews. Keep PRs at or below 400 changed lines with tests and screenshots of new UI. Use separate worktrees, run `swift build` and `Scripts/test`, check the packaged application, and wait for CI, integration review and owner approval before merges.

## Acceptance and deferrals

Target healthy foreground discovery within 35 seconds at p95. Measure local response below 100 ms at p95 with 500 cards. Verify a keyboard-only straightforward decision in under 15 seconds. Test revision changes, missing permissions, network loss, duplicate keys, delayed callbacks, account changes and restarts. A real owner trial requires five fleet PRs shipped through the inbox and the owner's judgment that it is faster than GitHub. Offline fixtures cannot establish that outcome.

V1 adds historical agent scorecards, saved queues, thread replies, more coverage providers and an optional relay. V2 adds indexed call graphs, incident correlation, cross-repository sequencing and deployment feedback. Keep automated merging and autonomous review submission outside this pilot.
