# Agent Inbox

[Home](../README.md) · [Setup](guide.md#first-run) · [Shortcuts](#keyboard-shortcuts) · [Author briefs](#add-a-brief-to-a-pr) · [Local feedback](#private-feedback-on-this-mac)

Connect GitHub, choose your repositories and press **⌘I**. The inbox shows open PRs even if their authors supply no brief. Browsing needs read access and makes no model calls.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/inbox-pilot-dark.webp"><img src="images/inbox-pilot-light.webp" width="100%" alt="The author of a draft sync change cites line 6. The simulated coverage report shows that it did not run."></picture>

In this fictional example, CI passed but the timestamp check on line 6 never ran. Select the missed line to inspect it. The screenshot uses simulated coverage. The bundled offline examples show **Unknown**.

## Review a change

In **Waiting**, choose a draft and press **M** or find **Mark ready for review…** in **⌘K**. Check the account, branch names and both commit IDs. Only **Mark ready for review** in the confirmation sheet changes the PR. This requests reviews from any code owners. The PR stays open, and the visualizer keeps its own selection and drafts.

If a check fails, **Inspect failed check** shows the job, whether GitHub requires it and the first failure annotation when available. **Open check** leads to the job or the PR checks page. **Approval required** shows requested reviewers when available. A request does not imply that person must approve. **Open #…** takes you to the parent of a stacked PR. Hidden or incomplete rules can still block merging.

1. Start in **Review**. Filter by repository, reported agent, CI or risk. Open the new-items indicator when you’re ready to see arrivals. **Waiting** includes drafts, running checks, apparent dependencies on open branches and PRs returned to their authors. **Snoozed** holds a revision until its wake time or a new push. **All** includes reviewed PRs that are still open.
2. Check the author’s claim. For example, if a PR says drafts survive a reload, open the cited line and look for the code that restores a saved draft. Follow the walkthrough into the implementation and tests. A risk label reflects local rules such as sensitive file names, large changes or possible external writes. A standard rating can still miss a bug.
3. For a second opinion, request independent analysis. Your selected Codex or Claude Code CLI receives the title, description, file names, counts and available patch excerpts. Check its citations and suggested test gap. The app reuses the result in memory for the same revision, provider and prompt version.
4. Press **R**, choose **Missing test** and enter “Please test reloading a saved draft in a second tab.” Check the account, PR, revision, event and public text. **⌘Return** confirms that review. Merging remains a separate action in the visualizer.

The Mac polls GitHub while the inbox is open. The target interval is 30 seconds while active and two minutes while inactive. Network loss and rate limits can delay refreshes. Treat stale rows and missing status details as unresolved. Refresh and check the latest head and base before deciding.

## Keyboard shortcuts

| Keys | Action |
| --- | --- |
| ⌘I | Toggle the inbox |
| J / K | Next / previous PR |
| 1 / 2 / 3 / 4 | Review / Waiting / Snoozed / All |
| ⌘F / ⌘R | Filter the queue / refresh GitHub |
| N / H | Reveal new arrivals / open review activity |
| E / D / V | Focus evidence / inspect the diff / choose a visualization |
| T | Open the [Socratic tutor](guide.md#learn-with-the-socratic-tutor) for this PR |
| A / R / C | Draft Looks good / Needs changes / Comment |
| M | Preview marking the selected draft ready for review |
| 1–5 in Needs changes | Choose a reason before typing the note |
| ⌘Return | Confirm the displayed action in the composer |
| S | Open snooze options or wake a snoozed PR |
| 1 / 2 / 3 in Snooze | In an hour / tomorrow at 9 AM / custom time |
| Return / Escape | Open the full review / step back |
| ⌘K / ? | Find commands / show shortcuts |

Letter shortcuts stay inactive while typing. No single letter submits a review.

## What goes to GitHub

Sending a review needs **Pull requests write**. On your own PRs and on drafts, all three choices use `COMMENT`. A positive comment cannot satisfy a required approval. On another author’s ready PR, **Looks good** sends `APPROVE`, **Needs changes** sends `REQUEST_CHANGES` and **Comment** sends `COMMENT`.

**Looks good** permits an optional note. **Needs changes** requires both a note and one reason. The public body for the example above reads

> Needs changes · Missing test
>
> Please test reloading a saved draft in a second tab.

**Comment** sends just the note. Keep secrets, run IDs and routing details out of every public field.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/inbox-confirm-dark.webp"><img src="images/inbox-confirm-light.webp" width="100%" alt="A self-authored PR has a comment-only preview asking for a test of simultaneous saves."></picture>

The app advances on confirmation, then rechecks the account, author, PR state and revisions before sending. Look in **Activity** for failures. If the response was lost, the app looks for a matching review on GitHub without resending it. Check GitHub before clearing an unconfirmed review. A refresh retries local delivery without posting another review.

## Read changed-line coverage

The pilot measures same-repository PRs in `ameya-deshmukh/superagent`. A [separate CI job](../.github/workflows/macos.yml) tests the exact PR head and exports LLVM counts for `Sources/`. The app needs **Actions read** and verifies that the latest matching workflow run succeeded. It checks the repository, PR, head, run, attempt and archive digest. The workflow retains artifacts for 14 days.

| Added line | Meaning |
| --- | --- |
| Executed | The report records a positive count. A hit alone cannot show what a test asserted. |
| Missed | The report records zero. Select a missed line to inspect it in the patch. |
| Unknown | The line lacks a usable count or a reliable patch location. This includes uninstrumented files, incomplete patches and invalid counters. |

Other repositories, fork PRs, missing permissions, unfinished checks and expired or mismatched reports can leave the whole measurement **Unknown**. Verify the tests and workflow if either changed in the PR.

## Add a brief to a PR

When opening a PR, include one HTML comment in the description. Replace the example head and references with the actual revision and update the block on every push. Anyone who can read the PR can read the comment, even when GitHub hides it in rendered Markdown.

```html
<!-- agent-inbox:v1
{
  "agent": "Codex",
  "head": "0123456789abcdef0123456789abcdef01234567",
  "change": "A reload restores the last saved draft.",
  "risk": "A second tab could restore an older draft over a newer edit.",
  "evidence": [{"path": "Sources/Editor/Drafts.swift", "line": 42}]
}
-->
```

- Keep the text between the marker and `-->` within 4,096 UTF-8 bytes. Use the full 40-character lowercase hexadecimal head SHA.
- Use 1–40 characters for `agent`. Start with an ASCII letter or digit. Subsequent characters can also include spaces, dots, underscores and hyphens. This name is self-reported.
- Give `change` up to 240 characters and `risk` up to 300. Use nonblank text without control characters.
- Cite 1–4 distinct added lines by exact repository-relative path (up to 512 characters) and one-based line number in the new file. A diff row number will point to the wrong place. Check for missing or truncated excerpts, limited to 12 KiB per file and 96 KiB per PR.

## Private feedback on this Mac

Use `~/Library/Application Support/PR Visualizer/Feedback/` as the root. The original directory name keeps existing feedback and agent integrations working after the rename. Keep it outside the repository. Restrict directories to the current user (0700) and files to that user (0600). These files are local metadata, accessible to other processes under the same Mac account. Never store credentials here.

**Before review**, an agent may place a regular UTF-8 JSON file of at most 16 KiB at `routes/<reviewer>/<owner>/<repo>/<number>-<headSHA>.json`. Lowercase the reviewing GitHub login, owner and repository name. For example, use `routes/sam/acme/editor/42-0123456789abcdef0123456789abcdef01234567.json`.

```json
{"missionID":"m17","missionName":"Save drafts","runID":"run8","route":"editor"}
```

All four fields are optional strings. The app treats the route as data. A missing file allows review without routing. An unreadable or malformed file blocks sending until corrected or removed.

**After GitHub confirms**, the app writes `outbox/<reviewID>.json`. The following fictional record illustrates version 1.

```json
{
  "version": 1,
  "id": "364B1ACD-8001-4E3F-9329-68133F368A3F",
  "reviewID": 37182,
  "account": "sam",
  "repository": "acme/editor",
  "number": 42,
  "headSHA": "0123456789abcdef0123456789abcdef01234567",
  "verdict": "Needs changes",
  "reason": "Missing test",
  "agent": "Codex",
  "routing": {"missionID":"m17","missionName":"Save drafts","runID":"run8","route":"editor"},
  "date": "2026-12-16T09:30:00Z",
  "deliveryIssue": false
}
```

- `id` identifies the local transaction. `date` is its ISO 8601 creation time. Deduplicate by the numeric GitHub `reviewID`. Check the account, repository, PR and head before acting.
- `verdict` is `Looks good`, `Needs changes` or `Comment`, including for self-authored PRs. Only `Needs changes` includes `reason`, one of `Bug`, `Missing test`, `Wrong approach`, `Scope` or `Style`. Absent `agent` and `routing` are omitted. Read the approved note on GitHub. The event omits its text.
- **After processing**, create an empty file at `ack/<reviewID>`, for example `ack/37182`, with no extension. Keep the marker. On reconciliation the app removes acknowledged exports and can recreate missing, unacknowledged files from `reviews.sqlite`. Leave the journal intact.
