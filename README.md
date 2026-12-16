<p align="center">
  <img src="docs/images/app-icon.png" width="92" height="92" alt="">
</p>
<h1 align="center">superagent</h1>
<p align="center"><strong>A Mac inbox for pull requests from your coding agents.</strong><br>
Read the claim, check the patch and send a decision from the keyboard.</p>

<p align="center">
  <a href="#try-it-on-your-mac">Get started</a> &nbsp; · &nbsp;
  <a href="#screenshots">Screenshots</a> &nbsp; · &nbsp;
  <a href="docs/agent-inbox.md">Agent setup</a> &nbsp; · &nbsp;
  <a href="docs/guide.md">User guide</a> &nbsp; · &nbsp;
  <a href="https://github.com/ameya-deshmukh/superagent/releases/latest">Releases</a>
</p>

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/inbox-pilot-dark.webp"><img src="docs/images/inbox-pilot-light.webp" width="100%" alt="Five PRs in superagent. The selected change passed CI, but its author cites a line the tests missed."></picture>

*Fictional PRs and simulated coverage. The screenshots follow your light or dark appearance.*

## What did the tests miss?

An agent opens **Keep drafts in sync across tabs**. CI passes. You move a meeting from Monday to Tuesday in one tab. What happens if someone is typing Friday in the other?

1. **Read the claim.** Press <kbd>⌘I</kbd> and move with <kbd>J</kbd> and <kbd>K</kbd>. The author says unsaved edits survive. Their brief links to the receiving tab and a browser test.
2. **Check the evidence.** Press <kbd>E</kbd>. In this example, the tests missed line 6 of `receive.ts`. The receiver ignores a save if its timestamp is **equal to** the local one. Two saves in the same millisecond could leave the tabs out of sync.
3. **Ask for the missing test.** Press <kbd>R</kbd>, choose **Missing test** and write “Please test two tabs saving in the same millisecond.” Check the preview. <kbd>⌘Return</kbd> sends it. On a PR you authored or a draft, GitHub receives a comment. Merging is a separate decision.

| Inspect the comparison | Preview the public review |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/patch-dark.png"><img src="docs/images/patch-light.png" width="100%" alt="Line 6 rejects a timestamp less than or equal to the local one."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/inbox-confirm-dark.webp"><img src="docs/images/inbox-confirm-light.webp" width="100%" alt="The reviewer requests a test of simultaneous saves on a self-authored PR."></picture> |

[How agents add a brief](docs/agent-inbox.md#add-a-brief-to-a-pr) · [How coverage is measured](docs/agent-inbox.md#read-changed-line-coverage) · [Local feedback delivery](docs/agent-inbox.md#private-feedback-on-this-mac)

## See the change play out

Press <kbd>V</kbd> and choose **Sketchbook**. Watch the same save before and after the change. Click the broadcast and ask why the receiver might skip an update. Follow the answer back to the patch.

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/sketchbook-dark.webp"><img src="docs/images/sketchbook-light.webp" width="100%" alt="Before the change, Tab B still says Monday. After the change, it receives Tuesday if no local edit is pending."></picture>

| [Eagle’s Eye](docs/gallery.md#eagles-eye) · Follow one request | [Change map](docs/gallery.md#change-map) · Trace dependencies |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/eagle-dark.webp"><img src="docs/images/eagle-light.webp" width="100%" alt="A save moves through the editor, storage and sync channel to the other window."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/flow-dark.webp"><img src="docs/images/flow-light.webp" width="100%" alt="Timestamping the draft enables sending updates and protecting edits."></picture> |
| **[Impact](docs/gallery.md#impact) · Pick where to start** | **[Walkthrough](docs/gallery.md#walkthrough) · Review step by step** |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/impact-dark.webp"><img src="docs/images/impact-light.webp" width="100%" alt="Protecting unsaved edits is the highest priority and involves three cited files."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/walkthrough-dark.webp"><img src="docs/images/walkthrough-light.webp" width="100%" alt="Four review steps start with assigning a timestamp to a draft."></picture> |

**Visualize chat** turns the thread into its own diagram. Switch views, play a path or ask for a concrete example. Here the incoming update says Tuesday, but an unsaved Friday edit stays in place.

| Point to a component | Follow both outcomes |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/thread-dark.png"><img src="docs/images/thread-light.png" width="100%" alt="A question about the receiving tab in Eagle’s Eye."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/chat-dark.webp"><img src="docs/images/chat-light.webp" width="100%" alt="A detached diagram shows when the other tab loads Tuesday and when it keeps Friday."></picture> |

## Try it on your Mac

**macOS 14+ · Swift 6 · MIT** &nbsp; [Build and test status](https://github.com/ameya-deshmukh/superagent/actions/workflows/macos.yml)

Build the current app with the macOS SDK. [Published builds](https://github.com/ameya-deshmukh/superagent/releases/latest) through 0.11.0 predate the inbox and redesign. The disk images use ad-hoc signing and lack Apple notarization.

```sh
git clone https://github.com/ameya-deshmukh/superagent.git
cd superagent
Scripts/build-app
open dist/superagent.app
```

- **Start offline.** Explore three sample PRs with <kbd>⇧⌘E</kbd>. Switch among all five views without a GitHub account or model. **Run sample** and **Ask** use your selected CLI.
- **Connect GitHub.** Sign in with `gh` or a fine-grained token and choose repositories. The app polls GitHub and needs no local checkout of the PR. Try <kbd>⌘K</kbd> in Agent Inbox to find a command.
- **Make it yours.** Press <kbd>⌥⌘,</kbd> to choose from six accents, move the sidebar or switch to compact spacing. Use native Liquid Glass on supported macOS 26 builds, Frost or Solid. [Appearance and accessibility](docs/guide.md#personalize-the-workspace)

Browsing makes no model calls. A generation request shares selected PR context through your Codex or Claude Code CLI. Verify explanations against the patch. Every GitHub write needs confirmation. [Permissions and data handling](SECURITY.md)

## Screenshots

[Open the guided gallery](docs/gallery.md) · [Watch Eagle’s Eye playback](https://github.com/ameya-deshmukh/superagent/releases/download/v0.9.0/Eagles-Eye-Deep-Dive.mp4)

| Appearance · Iris | Compact · Right sidebar |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/appearance-dark.webp"><img src="docs/images/appearance-light.webp" width="100%" alt="The palette controls theme, accent, surfaces, sidebar and spacing."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/compact-dark.webp"><img src="docs/images/compact-light.webp" width="100%" alt="Compact inbox rows to the right of the review."></picture> |

<details>
<summary><strong>Workspace, commands and setup</strong></summary>

| Frost · Lagoon | Choose a visualization |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/frost-dark.webp"><img src="docs/images/frost-light.webp" width="100%" alt="Frosted controls with a blue accent."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/inbox-styles-dark.webp"><img src="docs/images/inbox-styles-light.webp" width="100%" alt="Five ways to explore a PR."></picture> |

| Find a command | Keyboard shortcuts |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/inbox-commands-dark.webp"><img src="docs/images/inbox-commands-light.webp" width="100%" alt="Command search with keyboard shortcuts."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/shortcuts-dark.webp"><img src="docs/images/shortcuts-light.webp" width="100%" alt="Shortcuts for panels, questions and playback."></picture> |

| Check local tools | Try a sample |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/setup-dark.webp"><img src="docs/images/setup-light.webp" width="100%" alt="Local GitHub, Codex and Claude Code availability."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/samples-dark.webp"><img src="docs/images/samples-light.webp" width="100%" alt="The offline sample browser."></picture> |

| Connect GitHub | Choose repositories |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/connect-dark.webp"><img src="docs/images/connect-light.webp" width="100%" alt="Sign in with the CLI or a token."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/picker-dark.webp"><img src="docs/images/picker-light.webp" width="100%" alt="A fictional account selects a repository."></picture> |

</details>

<details>
<summary><strong>Component playback, conversations and earlier question views</strong></summary>

| Follow a PDF job | Inspect the component |
| --- | --- |
| <img src="docs/images/eagle-system.png" width="100%" alt="The browser closes before a PDF job starts."> | <img src="docs/images/eagle-inside.png" width="100%" alt="Operations inside the selected component."> |

| Compare the paths | Check the result |
| --- | --- |
| <img src="docs/images/eagle-compare.png" width="100%" alt="A closed session takes a different path."> | <img src="docs/images/eagle-after.png" width="100%" alt="The worker skips a launch after discovering the closed session."> |

| Read the replies | Ask with a screenshot |
| --- | --- |
| <img src="docs/images/diagram-thread.png" width="100%" alt="A two-turn thread about unsaved work."> | <img src="docs/images/image-chat.png" width="100%" alt="A screenshot attached to a Codex question."> |

| Earlier single-question view | Compare a proposed resolution |
| --- | --- |
| <img src="docs/images/diagram-question.png" width="100%" alt="The first version showed a single question."> | <img src="docs/images/codex-preview.png" width="100%" alt="A proposed conflict resolution keeps both a timeout and a retry option."> |

</details>

<details>
<summary><strong>Merge, update and recovery with simulated GitHub responses</strong></summary>

| Select a change | Check what will be shared |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/desk-dirty-dark.webp"><img src="docs/images/desk-dirty-light.webp" width="100%" alt="The selected PR has conflicting edits."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/dirty-dark.png"><img src="docs/images/dirty-light.png" width="100%" alt="The conflict resolution sheet describes its scope."></picture> |

| Update a branch | Confirm the destination |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/behind-dark.png"><img src="docs/images/behind-light.png" width="100%" alt="The base branch can be brought into the PR branch."></picture> | <img src="docs/images/squash.png" width="100%" alt="The confirmation shows branches and both commit IDs."> |

| Check pending or failed checks | Understand a blocked merge |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/unstable-dark.png"><img src="docs/images/unstable-light.png" width="100%" alt="A warning before a merge."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/blocked-dark.png"><img src="docs/images/blocked-light.png" width="100%" alt="Branch rules can block a merge."></picture> |

| Stop waiting | Check review activity |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/waiting-dark.png"><img src="docs/images/waiting-light.png" width="100%" alt="GitHub may still finish a request."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/inbox-activity-dark.png"><img src="docs/images/inbox-activity-light.png" width="100%" alt="An unconfirmed review requires verification."></picture> |

</details>

<details>
<summary><strong>Earlier inbox studies and review edge cases</strong></summary>

| Review queues | Author brief |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/inbox-sidebar-dark.png"><img src="docs/images/inbox-sidebar-light.png" width="100%" alt="An early queue with three examples."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/inbox-detail-dark.png"><img src="docs/images/inbox-detail-light.png" width="100%" alt="An early reading pane with author evidence."></picture> |

| Measured lines | Ready for review |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/inbox-lines-dark.png"><img src="docs/images/inbox-lines-light.png" width="100%" alt="A missed line in the coverage report."></picture> | <img src="docs/images/inbox-ready.png" width="100%" alt="A change request with a public note and reason."> |

</details>

<details>
<summary><strong>What if the author pushes while I review?</strong></summary>

The composer blocks submission when the revision changes. Reopen the latest revision and check the evidence again.

<img src="docs/images/inbox-stale.png" width="480" alt="The revision changed and the submission button is disabled.">

</details>

[Changelog](CHANGELOG.md) · [Contribute](CONTRIBUTING.md) · [Report a bug](https://github.com/ameya-deshmukh/superagent/issues/new/choose) · [Security](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [License](LICENSE) · [Font licenses](THIRD_PARTY_NOTICES.md)
