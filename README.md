<p align="center">
  <img src="docs/images/app-icon.png" width="88" height="88" alt="">
</p>
<h1 align="center">PR Visualizer</h1>
<p align="center"><strong>See what a pull request changes, one example at a time.</strong><br>
A native macOS app for reviewing GitHub PRs with Codex or Claude Code.</p>

<p align="center">
  <a href="https://github.com/ameya-deshmukh/pr-visualizer/releases/latest/download/PR-Visualizer-arm64.dmg"><strong>Download for Apple silicon ↓</strong></a> &nbsp;·&nbsp;
  <a href="https://github.com/ameya-deshmukh/pr-visualizer/releases/latest">Release notes</a> &nbsp;·&nbsp;
  <a href="docs/gallery.md">Gallery</a> &nbsp;·&nbsp;
  <a href="docs/guide.md">User guide</a>
</p>

<picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/sketchbook-dark.png"><img src="docs/images/sketchbook-light.png" width="100%" alt="Sketchbook compares two tabs. Before the change, the second tab still shows Monday. After the change, both show Tuesday."></picture>

You move a meeting from Monday to Tuesday in one tab. **What happens in the other tab?** Sketchbook plays the same save before and after the PR. Click the broadcast in the diagram and ask what happens if someone is still typing. Then open the cited patch to check the answer.

## Five ways to read one PR

| [Eagle’s Eye](docs/gallery.md#eagles-eye) | [Change map](docs/gallery.md#change-map) |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/eagle-dark.png"><img src="docs/images/eagle-light.png" width="100%" alt="A repository map connects the editor, saved drafts, sync and the other window."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/flow-dark.png"><img src="docs/images/flow-light.png" width="100%" alt="A timestamp change fans out into sending updates and protecting edits."></picture> |
| Play the scenario on a reusable system map. Zoom into a component to follow its operations and state. | Follow dependencies from the entry point to the tests. Select a node to see the files behind it. |
| **[Impact](docs/gallery.md#impact)** | **[Walkthrough](docs/gallery.md#walkthrough)** |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/impact-dark.png"><img src="docs/images/impact-light.png" width="100%" alt="Priority bars show that protecting edits involves three cited files."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/walkthrough-dark.png"><img src="docs/images/walkthrough-light.png" width="100%" alt="Four review steps begin with assigning a timestamp to each draft."></picture> |
| Pick a starting point by review priority. Bar length counts the files each area cites. | Read the change in order, with a question to check at each step and links into the diff. |

[Explore Sketchbook](docs/gallery.md#sketchbook) · [Watch Eagle’s Eye in action (MP4)](https://github.com/ameya-deshmukh/pr-visualizer/releases/download/v0.9.0/Eagles-Eye-Deep-Dive.mp4) · [See every screen](docs/gallery.md)

## Try it on your Mac

**macOS 14 or later · Apple silicon · MIT** &nbsp; [macOS build and tests](https://github.com/ameya-deshmukh/pr-visualizer/actions/workflows/macos.yml)

1. Download the [disk image](https://github.com/ameya-deshmukh/pr-visualizer/releases/latest/download/PR-Visualizer-arm64.dmg) and [SHA256SUMS](https://github.com/ameya-deshmukh/pr-visualizer/releases/latest/download/SHA256SUMS) into the same folder. Run `shasum -a 256 -c SHA256SUMS` there, then open the DMG and drag **PR Visualizer** to Applications.
2. Try **Keep drafts in sync across tabs**. Use **Style** to switch between all five views. The three bundled PRs work offline without an account or model. Open them any time with **⇧⌘E**.
3. For your own PRs, connect GitHub through `gh` or a fine-grained token. Pick repositories, a PR and a signed-in CLI, then choose **Visualize**. No local checkout is required.

> The downloadable app is ad-hoc signed and has no Apple notarization. macOS may block it. You can [build from source](#build-from-source) with Swift 6.

## Follow a question back to the code

Click a shape or highlight a phrase to start a thread. Ask follow-ups, paste screenshots into Codex, and open the patches cited by each answer. Claude Code supports text questions.

Use [**Visualize chat**](docs/guide.md#visualize-a-chat) (⌥⌘G) to turn the whole thread into a diagram. Switch among five styles locally, play a path, or ask for a concrete example. Each step can take you back to the concept and replies that explain it.

![A thread on the broadcast step explains how another tab preserves unsaved edits.](docs/images/diagram-thread.png)

**Work through the queue.** Filter open PRs, move the sidebar to either side, and use **⌘[** and **⌘]** to move between matches. When a PR is ready, review its base and head before confirming a squash merge. You can also update a branch or preview a Codex conflict resolution before pushing it. [See the review controls →](docs/gallery.md#review-queue)

**Review agent PRs.** In the [Agent Inbox pilot](docs/agent-inbox.md), press **⌘I** to switch between the queue and the visualizer. Check the author’s brief against the exact lines it cites, inspect missed lines when coverage is available, then preview a review before sending it. PRs opened under your own account receive comment reviews. Browsing needs no model. [Build the pilot from source](#build-from-source).

**Choose what you share.** Browsing is read-only. Each GitHub write requires confirmation. Generating a view or asking a question sends selected PR context to your CLI, which may send it to its provider. **Resolve with Codex** sends conflict context separately. Simulations are inferred from the patch and can be wrong. Verify the code and checks before merging. [Permissions and data handling →](SECURITY.md)

## Build from source

On a Mac with Swift 6 and the macOS SDK, run these commands from the repository root. The app uses SwiftUI and Apple frameworks with no third-party package dependencies.

```sh
swift build
Scripts/test
Scripts/build-app
open "dist/PR Visualizer.app"
```

[Changelog](CHANGELOG.md) · [Contribute](CONTRIBUTING.md) · [Report a bug](https://github.com/ameya-deshmukh/pr-visualizer/issues/new/choose) · [Security](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [MIT license](LICENSE) · [Font licenses](THIRD_PARTY_NOTICES.md)
