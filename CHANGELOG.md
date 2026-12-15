# Changelog

## [0.10.0](https://github.com/ameya-deshmukh/pr-visualizer/releases/tag/v0.10.0) · 2026-12-15

### Ask about a specific part of Eagle’s Eye

- **Point & ask** (⌥⌘K) pauses playback. Pick a component, part, operation or timeline step to open its own thread without moving the playhead. You can also right-click an item or highlight a phrase.
- Compare what reached the selection in **Before** and **After**. **Go deeper** drafts an editable question. Only **Ask** sends it to your chosen CLI.
- Before generating a scenario, select a map component and choose **Ask with patch…** to supply one changed file as context.
- Try the [tab-sync example](docs/guide.md#asking-about-a-specific-component) to see why a new draft might leave another tab’s edits untouched.

### Review controls

- The queue counter reserves room for the largest index. Navigation arrows and the review action keep their spacing as the PR status changes.

Requires Apple silicon and macOS 14 or later. The app uses an ad-hoc signature and has no Apple notarization. Generated scenarios can miss behavior. Verify important claims against the patch.

## [0.9.0](https://github.com/ameya-deshmukh/pr-visualizer/releases/tag/v0.9.0) · 2026-12-14

First packaged GitHub release. The download targets Apple silicon on macOS 14 or later.

### New in the app

- Open **Help → Explore Sample PRs** with **⇧⌘E** to try three fictional PRs across five views without leaving your current review. Browsing works offline.
- Check for GitHub CLI, Codex CLI and Claude Code in **Setup and Diagnostics**. Copy a report containing only version, architecture and availability information.
- Find keyboard shortcuts, the setup guide and release notes in Help.

### Distribution and documentation

- The [gallery](docs/gallery.md) shows every review style, nested playback, diagram threads, image questions and merge controls. The [guide](docs/guide.md) explains permissions, setup and troubleshooting.
- macOS CI builds, tests and packages pull requests. The disk image ships with a SHA-256 digest. Verification checks the mounted app, architecture, resources and licenses.
- The project uses the [MIT license](LICENSE). The bundled fonts keep their [SIL Open Font Licenses](THIRD_PARTY_NOTICES.md).

### Known limits

The app is ad-hoc signed and has no Apple notarization. If macOS blocks it, [build from source](CONTRIBUTING.md). Generated scenarios are illustrations based on bounded patch excerpts. They can omit behavior. Verify important claims in the code.

## Earlier development builds

| Version | Highlights |
| --- | --- |
| 0.8.0 | PR queue navigation, squash merging, branch updates and previewable Codex conflict resolutions. |
| 0.7.0 | Eagle’s Eye component drill-down, operation histories and side-by-side comparisons. |
| 0.6.0 | Eagle’s Eye repository maps and scenario playback. |
| 0.5.0 | Paste, drop and preview images in Codex threads. |
| 0.4.0 | Ask follow-up questions in a thread for each selection. |
| 0.3.0 | Highlight words, phrases and diagram elements to ask about them. |
| 0.2.1 | GitHub profile photos in the sidebar. |
| 0.2.0 | Sketchbook illustrations and a style picker. |
| 0.1.0 | Native GitHub review inbox with Change map, Impact and Walkthrough. |
