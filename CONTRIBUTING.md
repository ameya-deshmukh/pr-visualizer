# Contributing to superagent

A good first change might be a clearer explanation in a sample PR, a keyboard accessibility fix or a regression test for a confusing error. You can work on the whole review interface without signing in to GitHub or an AI provider.

## Run the app

Use macOS 14 or later with a Swift 6 toolchain and the macOS SDK. Clone your fork, create a branch off `main`, and run these commands from the project root.

```sh
swift build
Scripts/test
Scripts/build-app
open dist
```

Double-click **superagent** in the Finder window that opens.

For a fast debug build use `CONFIGURATION=debug Scripts/build-app`. The test script locates Swift Testing with Xcode or the standalone Command Line Tools. To narrow a run, try `Scripts/test --filter QueueTests`.

The packaged app shares its preferences and Keychain service with an installed copy. Use **Help → Explore Sample PRs** to test fictional data without disconnecting your account. Never use a real branch to exercise a write in tests.

## Find the right code

| Area | Starting point |
| --- | --- |
| GitHub transport, repository selection and revision checks | [PRCore/GitHub](Sources/PRCore/GitHub) |
| Prompt budgets, schemas and output validation | [PRCore/Harness](Sources/PRCore/Harness) |
| Three-way merges and proposed edits | [PRCore/Conflicts](Sources/PRCore/Conflicts) |
| Workspace state, navigation, setup and questions | [PRVisualizer/Workspace](Sources/PRVisualizer/Workspace) |
| Sample data and step-based views | [PRVisualizer/Canvas](Sources/PRVisualizer/Canvas) |
| Illustrated views and playback | [Sketchbook](Sources/PRVisualizer/Sketchbook) and [Eagle](Sources/PRVisualizer/Eagle) |

Keep network requests, disk access and subprocesses outside the main actor. Keep UI state on the main actor, cancel obsolete work and recheck the selected PR after asynchronous operations. Prefer Swift and Apple frameworks. Read the [project guidelines](AGENTS.md) before changing a trust boundary.

## Send a change

1. Keep the PR focused on one behavior. Explain the user problem and give a reproducible example. For a stacked change, link the parent PR.
2. Add a failure case alongside the happy path. Use synthetic PRs, stub transports, local shell fixtures and disposable bare Git remotes. Keep the test suite offline.
3. Run `swift build` and `Scripts/test`. For packaging changes, run `Scripts/package-dmg` on a Mac. It runs `Scripts/verify-dmg` automatically.
4. Check UI changes at 960 × 620 points in both appearances. Try keyboard navigation, Reduce Motion and long titles. Include a screenshot using the bundled samples if it helps explain the change.
5. Review the staged diff and your Git author email. Exclude credentials, private PRs, provider transcripts, build products and local paths. Use GitHub’s [email privacy settings](https://github.com/settings/emails) if needed.

Bug reports are most useful with the selected style, steps and the output of **Help → Setup and Diagnostics → Copy diagnostics**. Check the text before sharing. For security issues, use [private reporting](SECURITY.md).

Contributions to project code use the [MIT license](LICENSE). The bundled fonts keep their [own licenses](THIRD_PARTY_NOTICES.md). Please follow the [code of conduct](CODE_OF_CONDUCT.md).

Maintainers can follow the [release checklist](docs/releasing.md) to prepare, package and verify a new version.
