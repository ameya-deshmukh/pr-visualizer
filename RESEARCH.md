# superagent · Agent Inbox research

## The opportunity

The owner often opens fleet PRs under one GitHub account. Git author alone cannot tell the reviewer which mission produced a change. The useful unit of work is deciding whether **this revision** meets its intent. Preserve the route back to its agent, show what independent evidence says, and make a correction reach the next iteration.

The existing SwiftUI app has five visual explanations, chat, bounded patch excerpts, gh and Keychain connections, and separately confirmed GitHub actions. Reuse those features. An inbox needs a stable queue, measured evidence, explicit review submission and a durable record of uncertain outcomes.

## Interaction principles

| Source | Observed pattern | Decision for superagent |
| --- | --- | --- |
| [Superhuman speed](https://blog.superhuman.com/superhuman-is-built-for-speed/), [splits](https://help.superhuman.com/hc/en-us/articles/46005619081101-Default-Split-Inbox) and [auto-advance](https://new.superhuman.com/customize-auto-advance-105068) | Short local interactions, focused queues and continuous triage | Budget 100 ms from keystroke to visible response. Keep the next decision in memory. |
| [Linear Inbox](https://linear.app/docs/inbox) and [design refresh](https://linear.app/now/behind-the-latest-design-refresh) | Prioritization, snoozing and deliberate differences in visual weight | Give the change the strongest type. Reserve color for meaning. |
| [Shortwave](https://www.shortwave.com/docs/references/shortcuts/) | Completion and movement are a single keyboard action | Move once after confirmation. New arrivals must preserve focus. |
| [Raycast](https://manual.raycast.com/action-panel) | Each selection has contextual commands | Pair a small keyboard vocabulary with a discoverable command menu. |
| [Baremetrics](https://help.baremetrics.com/en/articles/5379934-segment-your-metrics) | Segment a metric by relevant attributes | Let a reviewer inspect the PRs behind agent totals. Avoid scores with hidden denominators. |

## What reviewers can verify

A [field study of LLM-assisted review](https://arxiv.org/abs/2505.16339) describes context switching, missing context and concerns about false positives. In a [preprint analyzing 54,791 generated comments](https://arxiv.org/abs/2607.21997), incorrect suggestions and intentional design decisions were prominent in the coded sample of unresolved discussions. Resolution is an imperfect proxy for trust. A [benchmark comparing model findings with human feedback](https://arxiv.org/abs/2603.26130) also shows why a clean AI result is insufficient evidence for approval.

Surface one plausible failure scenario, the exact supporting hunk and missing evidence. Label authorship. Provide a path to inspect the full change. Never treat a generated claim as an observed test result.

| Review tool | Useful behavior | Our choice |
| --- | --- | --- |
| [Graphite](https://graphite.com/docs/key-features) | Configurable sections and stacked branches | Show the waiting parent, keep verdicts separate. |
| [CodeRabbit](https://www.coderabbit.ai/blog/explainable-prs-and-smarter-reviewer-routing) | Layered walkthroughs | Organize the path from behavior through implementation to tests. |
| [Greptile](https://www.greptile.com/open-source) | Explained confidence and severity | Show a reason for review priority. A numerical probability would imply calibration we have not measured. |
| [Ellipsis](https://www.ellipsis.dev/docs/code-review) | Review runs tied to pushes with configurable spend | Bind evidence to revisions and make independent calls explicit. |
| [cubic](https://www.cubic.dev/blog/coding-agents-out-of-beta) | Send review findings to coding agents | Return a short, structured reason with the confirmed review. |

The proposal's reference to “Cubbit” was ambiguous. [Cubbit](https://www.cubbit.io/) describes storage. The review comparison above uses cubic.

## Prior art

[Shepherd](https://github.com/schnaq/shepherd) already describes a native review inbox, frozen sessions, attribution and comparisons between claims and evidence. [Inbox](https://github.com/gricha/inbox) brings agent sessions and blocked work into a prioritized queue. [GitHub Copilot](https://docs.github.com/en/copilot/how-tos/github-copilot-app/managing-issues-and-pull-requests) links PRs, agent sessions, reviews and follow-up changes. These are documented capabilities, not comparative performance measurements.

Our bet is that this owner's review loop benefits from an explicit mission association, a direct path from one disputed claim into the existing interactive diagrams, and a private record of the human decision that the originating agent can consume. [Agent Trace](https://agent-trace.dev/) is relevant to future file-level attribution. A PR-level brief is sufficient for the pilot.

## Technical decisions

* **Freshness.** [GitHub recommends webhooks and documents efficient polling](https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api). The owner chose Mac-only operation. Conditional REST pages and rate-aware scheduling trade instant delivery for no public receiver. Poll check and review state independently because unchanged list data cannot establish that CI is unchanged.
* **Context.** [GraphQL pull requests](https://docs.github.com/en/graphql/reference/pulls) expose review decisions, resolved and outdated thread flags. [Commit rollups](https://docs.github.com/en/graphql/reference/commits) supply check status. Respect [pagination](https://docs.github.com/en/graphql/guides/using-pagination-in-the-graphql-api) and [query budgets](https://docs.github.com/en/graphql/overview/rate-limits-and-query-limits-for-the-graphql-api). Missing access leaves an unknown field.
* **Evidence.** Use [GitHub's three-dot PR diff](https://docs.github.com/en/pull-requests/reference/branches) with [original patch coordinates](https://git-scm.com/docs/diff-format). Preserve renames, omitted data and truncation. [IndexStoreDB](https://github.com/swiftlang/indexstore-db) uses compiler-generated indexes for symbol relationships. Defer transitive impact until those indexes exist. Never run a PR from the app.
* **Coverage.** [Patch coverage](https://docs.codecov.com/docs/coverage-percentages) and overall coverage answer different questions. Join [LLVM line counts](https://llvm.org/docs/CommandGuide/llvm-cov.html) from [Actions artifacts](https://docs.github.com/en/rest/actions/artifacts) to added head lines. A [pull_request workflow's default checkout](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows) can be a synthetic merge commit. Check the actual tested revision.
* **Cost.** Reuse a short revision-bound agent brief. On explicit request, send the existing bounded evidence through a tool-disabled CLI. Ask for behavior, a failure condition and exact citations. Validate against the supplied excerpt, cache in memory and discard stale responses. [Generated feedback can be wrong](https://docs.github.com/en/copilot/responsible-use/agents).
* **Verdicts.** [GitHub excludes author self-approval](https://docs.github.com/en/pull-requests/how-tos/review-pull-requests/approving-a-pull-request-with-required-reviews). Use [comment reviews](https://docs.github.com/en/rest/pulls/reviews) for the owner's PRs. Use [optimistic presentation](https://react.dev/reference/react/useOptimistic) to advance while the confirmed action is outstanding. Keep delivery and queue position independent. Reconcile lost replies with reads.

## Local feasibility checks

In the pilot repository at `e038d3f`, the first 14 PRs shared the owner's GitHub identity. One read-only GraphQL query returned the two open PRs, both drafts with successful check rollups. The installed gh returned a nonzero exit status on a conditional HTTP 304. Preserve the cached response in that case.

All 94 tests on that main revision passed with coverage enabled. Comparing `53cec1e` to `e038d3f` against that local LLVM report found 181 added source lines. Of those, 43 executed, 124 had zero executions and 14 lacked measurements. These are local observations for that comparison only. They do not establish coverage for any other revision.
