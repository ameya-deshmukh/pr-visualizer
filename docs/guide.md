# superagent user guide

[Home](../README.md) · [Screenshot gallery](gallery.md) · [First run](#first-run) · [Permissions](#access-and-data-handling) · [Shortcuts](#keyboard-shortcuts) · [Troubleshooting](#troubleshooting)

Review open GitHub pull requests in a native SwiftUI app for macOS 14 and later. No repository checkout is needed.

| Style | How to use it |
| --- | --- |
| Sketchbook | Follow the same input through the old and new behavior. Pause or replay the illustrations, read a worked example and open the cited patches. |
| Eagle’s Eye | Play one scenario twice on the same repository map. Zoom from the system into the actors, operations and state changes behind each outcome. |
| Change map | Follow dependencies from an entry point to downstream changes. Select a node to see its explanation and files. |
| Impact | Start with the highest review priority. Each bar measures the number of files cited for that area. |
| Walkthrough | Step through the review in reading order and inspect the suggested checks. |

Select a file link to inspect its patch. The file list before generation compares lines added and removed, scaled to the largest change in that PR.

## Install or build

Upgrading from PR Visualizer? Quit the old app before replacing it. Your preferences carry over. Open chats and lessons end when you quit.

Download the Apple silicon DMG and SHA256SUMS from the [latest release](https://github.com/ameya-deshmukh/superagent/releases/latest). In the folder containing both files, run `shasum -a 256 -c SHA256SUMS` and check for `OK`. Open the disk image and drag the app to Applications. The current app uses an ad-hoc signature. It lacks a Developer ID signature and Apple notarization, so macOS may block it.

To build locally, install a Swift 6 toolchain with the macOS SDK and run these commands from the repository root.

```sh
swift build
Scripts/test
Scripts/build-app
open dist
```

Double-click **superagent** in the Finder window that opens.

Use `Scripts/package-dmg` to build and verify a disk image for the current architecture. The scripts use Apple's command-line tools and have no external package dependencies. `Scripts/test` locates Swift Testing with either Xcode or the standalone Command Line Tools.

## First run

Choose **Help → Setup and Diagnostics** to check for GitHub CLI, Codex CLI and Claude Code. **Found** means the executable is installed. Sign in through the tool before using it. You can skip this for the built-in examples.

To try the samples while connected, press **⇧⌘E** or choose **Help → Explore Sample PRs**. Pick an example and a style in this separate window. **Done** returns to your original workspace. Replaying and switching styles are offline. **Run sample** and **Ask** use the selected CLI.

1. Explore the three bundled sample PRs offline. The app starts in **Sketchbook**. Use **Style** to switch views. **Run sample** sends the selected fictional change to the chosen CLI to test generation.
2. Select **Connect GitHub**. Continue with your existing `gh auth login` session or use a fine-grained token. Choose repositories and click **Apply**. You can also type an exact `owner/repo` name and click **Add**.
3. Pick an open PR, a style and a signed-in harness. Inspect the changes, then choose **Visualize**. Changing the style, harness or PR cancels pending generation. Results for each style and harness remain in memory while you stay on the same PR.
4. Hide the sidebar from the toolbar or move it in **Appearance**. Manage repositories from the account button. Disconnect to return to samples. Disconnecting removes the app's saved token, if any, and leaves the CLI account unchanged.

## Personalize the workspace

Open **View → Appearance** or press **⌥⌘,**. Changes apply immediately and stay on this Mac. The palette also controls the detached chat diagram.

- **System**, **Light** and **Dark** control the window appearance. Sketchbook keeps its paper background.
- **Jade**, **Lagoon**, **Iris**, **Rose**, **Amber** and **Graphite** set the accent. Warnings, additions and deletions keep their own colors.
- **Glass** uses native Liquid Glass on macOS 26 with a compatible build. Earlier systems use **Frost**. Choose **Solid** for opaque controls. Increase Contrast or Reduce Transparency in macOS also makes these surfaces solid.
- **Right** moves both sidebars. **Compact spacing** fits more rows in the queue. **Restore defaults** returns to the left sidebar, regular spacing, System, Jade and Glass.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/appearance-dark.webp"><img src="images/appearance-light.webp" width="100%" alt="Appearance palette with Iris selected, surface choices, sidebar position and compact spacing."></picture>

## Work through a PR queue

Press **⌘I** to toggle [Agent Inbox](agent-inbox.md). The pilot brings together author briefs, changed-line coverage and human-confirmed reviews. Return to the visualizer to explore a diagram or merge a PR.

Filter the inbox, then use the title bar arrows or **⌘[** and **⌘]** from any style. Selecting a PR loads its changes and asks GitHub for merge readiness. The action in the title bar reflects that PR’s current status.

- **Squash & merge** shows the repository, PR number, source and destination branches and both revisions. Confirm to create one commit on the displayed base. For stacked PRs, check the destination carefully. A successful merge removes the PR and selects the next matching one. A warning appears if GitHub reports unstable checks.
- **Update branch** asks GitHub to bring the base into a branch that must catch up. Check the refreshed PR before merging. GitHub may take a moment to update it.
- **Resolve conflicts → Resolve with Codex** prepares a temporary Git merge and sends the title, paths, conflict blocks and up to eight nearby lines on each side to Codex. This uses the signed-in local Codex CLI even if another visualization harness is selected. Compare both sides with each proposed replacement. **Discard** leaves the branch unchanged. **Push resolution** adds a merge commit to the PR branch and reloads it. Squash merging requires a separate confirmation.
- **Mark ready… → Mark ready for review** opens a draft for review and asks any code owners to review it. The [PR author or someone with write access](https://docs.github.com/en/pull-requests/how-tos/create-pull-requests/changing-the-stage-of-a-pull-request) can do this. The PR stays selected and merging requires separate confirmation. For a draft with conflicts, choose **Resolve conflicts → Mark draft ready for review…**.
- **Check failed**, **Needs approval** or **Check blockers** opens the current requirements. Choose **Inspect failed check** to see a job and its first failure annotation when available. A check can fail without being a required merge condition. Refresh after checks, approvals or changes to the PR.

Browsing requires only read access. To [squash merge](https://docs.github.com/en/rest/pulls/pulls#merge-a-pull-request) or push a resolution, the account needs **Contents write** on the selected repository. The [Update branch](https://docs.github.com/en/rest/pulls/pulls#update-a-pull-request-branch) action needs **Pull requests write**. The app rechecks your account and both revisions and pins code changes to the reviewed head. GitHub accepts only a PR ID for the draft change. The app checks both revisions before and after that request, but a push can land in between. If the result is uncertain, check GitHub before retrying. Branch rules still apply.

Conflict resolution needs Apple Git with [merge-tree --write-tree](https://git-scm.com/docs/git-merge-tree). It fetches Git objects into a private temporary bare repository, with no checkout or execution of PR code. The app removes the temporary repository after you discard or finish the review. It supports ordinary UTF-8 text conflicts in the same repository, up to 40 conflict blocks, 1 MiB per conflicted file, 4 MiB total, and a 160 KiB prompt. Fork updates, binary or structural conflicts and larger merges need manual handling. Codex has no Git access and its proposed edits are untested. Verify the changes and checks before merging.

## Trying Eagle’s Eye

1. Choose **Style → Eagle’s Eye → Map → Play sample run**. Watch what happens when a PDF job arrives after its browser session closes. This fictional example works offline, including when you’re signed in.
2. Pick a real PR. **Map → Build repository map** reads default-branch filenames and infers up to four groups with three components each. The app draws the assets locally. You can also go straight to **Visualize** to build the map and request a scenario in one step.
3. Press **Play**. **Follow** opens the inside view as the example runs. A moving dot traces each handoff. The path above the diagram shows where this event fits in the system. Click any stop to return to it.
4. **Regenerate** asks the selected harness for a new scenario using the same map. **Map → Rebuild repository map** refreshes the assets without a model call. If the map changes, choose **Visualize** again to generate a matching scenario.

The app saves the ordered group names, component labels and icons in local preferences for each account and repository. Removing a repository or disconnecting clears its map. GitHub may return a partial tree for a large repository. When the tree is unavailable, the app labels the map **PR files only** and keeps it in memory for that selection.

### Reading a component

- **System** returns to the full map at the same point in time. The magnifying glass marks components that this scenario visits. Click one to see the parts involved. If an entire run happens inside one component, the path shows events within it.
- **Inside a component**, each column shows a part and the latest value it handled. Click an operation to seek to it. Faded, dashed operations occur only in the other run. The view shows up to three interacting parts and four operations per part at once.
- **Parts** lists the full set. Select a part or click its column heading to see what it owns and compare its complete Before and After histories. Longer histories scroll horizontally. Click any operation to return to that point. **Compare** highlights a changed decision when possible.
- **View context** opens nearby lines from the actual patch when the cited symbol matches. The file link opens the full available patch.

These inner views simulate one example from the selected PR’s patch excerpts. They can include inferred stages, and the model can miss details. The app never runs the PR. Only the top-level repository map persists. The deeper parts and paths are rebuilt with each scenario.

### Asking about a specific component

Before generating a scenario, you can click a component on the repository map and choose **Ask with patch…**. Select a changed file to use as context. The map is based on filenames, so this choice alone does not establish that the component owns the change.

With a scenario open, the diagram supplies the relevant patches. Try it on a sample PR.

1. In **Help → Explore Sample PRs**, open **Keep drafts in sync across tabs** in Eagle’s Eye. Leave playback on **Tab A**.
2. Click **Point & ask** (⌥⌘K), then **Revision guard**. The blue outline marks your selection while the playhead stays on Tab A. Before skips this component. After checks for conflicts.
3. Click **Go deeper** to draft a question, or type your own. Edit the draft, then press **Ask Codex** or **Ask Claude Code** to send it. In this example the only cited patch is `src/editor/receive.ts`.

You can also right-click a card, part, operation or timeline step and choose **Ask about…**. To ask about a phrase, double-click a word or drag across the text. When neither run visits a component, the panel says so and uses the scenario’s files as background. The separate **Play sample run** PDF demo stays offline.

## Reading a sketch

The question highlights one consequence of the change. Both rows start with the same event in blue. Follow the orange arrows to see the old outcome and the green arrows to see the new one. Use **Replay** to run the animation again without calling the harness. With Reduce Motion enabled, the complete sketch appears immediately. The info button shows the original PR details.

The app draws the illustrations locally from a fixed set of shapes, labels and marks. The [Caveat](../Resources/Sketchbook/Caveat-OFL.txt) and [Figtree](../Resources/Sketchbook/Figtree-OFL.txt) typefaces are bundled under the SIL Open Font License.

## Learn with the Socratic tutor

Press **T** in Agent Inbox or **⌥⌘T** in a review. Pick **Whole PR** or point to part of a diagram and choose **Use selection**. Click the info button to see how the tutor teaches and what it sends. Choose **Start with Codex** or **Start with Claude Code** for the first question. You can start from the patch before generating a diagram.

1. Predict what happens with a concrete input. In sample PR #482, would an unsaved edit in Tab B survive a save in Tab A? Enter your reasoning and press **⌘Return**. Select a file link to verify the feedback.
2. Trace the result through the system. **Hint** asks a smaller question. **Explain** gives the answer and tries a variation. Neither sends your draft or advances the lesson.
3. Test an edge case, such as equal timestamps. The tutor evaluates each answer. Check its claims against the patch.

Each topic keeps its own draft and progress. Use the topic menu to return to a previous one. **Chat** opens the current question in a separate composer when no thread is open. You decide whether to send it. The tutor stays available across style changes. Hiding it cancels pending work. Changing PRs, revisions or providers, or quitting, clears lessons.

## Revise a diagram

Use the field below a PR diagram to ask for a specific change. For example, enter “Show what happens if Tab B is offline when Tab A saves Tuesday.” Press **Return** or choose **Update diagram**. To ask a question while keeping the picture as it is, use chat.

The selected CLI receives your instruction, the current diagram and the usual PR evidence for that style. The app leaves out chat messages, their screenshots and tutor answers. The previous picture stays visible while you wait. **Undo diagram edit** restores the last version without another model request.

## Save a diagram

For a connected PR, open **History** in the review or use the clock in the chat diagram window. Choose **Save snapshot** to keep the current picture. **Auto-save for this PR** is off by default. Turn it on to keep future completed PR and chat diagrams for that PR.

Open **File → Diagram History…** (⇧⌘D) to revisit a saved image, including one from a closed PR in a selected repository. Pick a PR, filter by revision or chat and choose a timestamp. You can zoom, copy or delete a snapshot. Each PNG captures a single view. It cannot restore a conversation, resume playback or reopen an editable diagram.

Saved images may show private project details. They remain on this Mac after you disconnect. Each PR can hold up to 60 snapshots or 128 MiB, whichever comes first. If history fills up, delete an older snapshot to make room.

## Ask about a diagram

Click a drawing in Sketchbook, or double-click a word or drag across a phrase in the diagram's explanation. In Change map, Impact and Walkthrough, you can also select a step and click **Explain**, or right-click it for the same action.

Leave the first question blank for a short explanation, or ask something specific like “When does SessionPool release the browser?” Click **Ask Codex** or **Ask Claude Code**. Use **Ask a follow-up** to continue with “What if it times out?” Each reply keeps its own links to the supporting patches.

Scroll through the conversation or use **Expand thread** for more room. **Escape** hides the thread and cancels any pending question. Use **Resume** or reselect the same highlight to return. Each highlight has a separate thread in memory. Switching PRs, changing the main review style or harness, regenerating the main review or closing the app clears these threads. Switching styles in the **Chat diagram** window keeps the conversation intact.

### Visualize a chat

After the first reply, click **Visualize chat** (⌥⌘G). The selected CLI turns all completed exchanges in the current thread into a diagram. For example, ask what happens when a second tab has unsaved work. The diagram can branch from the revision check to **Apply Tuesday** or **Keep Friday**.

- Select a card to read the questions and replies behind it, including any screenshots and file references. Use **Fit** to see the full diagram or **Copy image** for a full-resolution PNG.
- Keep chatting in the main window. **Refresh diagram** includes new replies. Reopening **Chat diagram** reuses the last successful image. Closing the panel cancels an unfinished request and leaves your chat and review in place.
- The request includes the thread title, every question, answer and cited path, with no extra patches or unsent drafts. For chats with screenshots, choose text only or explicitly resend the previously shared images to Codex (up to four distinct screenshots). A provider can reject a long conversation. The app never discards earlier messages to make the diagram fit.

#### Explore the same conversation

The first request assigns each concept a drawing and label from the bundled library. The panel reuses that information across styles. Switching styles, choosing a path, changing depth, playing the diagram and copying an image all work locally.

| Style | What to look for |
| --- | --- |
| Sketchbook | Follow illustrated objects and values as they change. |
| Eagle’s Eye | See where a decision splits into different outcomes. |
| Change map | Inspect the connections and the number of replies supporting each concept. |
| Impact | Compare the number of distinct files cited by each concept’s replies. Multiple concepts can refer to the same file. |
| Walkthrough | Read one path as numbered steps. Use the outcome picker to change paths. |

Choose **Overview** for a quick read or **Details** to see the explanation on each card. Choose an outcome to isolate its path. **Play** traces one path at a time. Select a card to inspect its sources, or use **⌥←** and **⌥→** to step through the path. The speed picker appears in wider windows. Reduce Motion keeps the active step highlighted without the moving signal.

#### Ask for a concrete example

Type a question at the bottom of the diagram and press **Return**. Try “How would this work in a storefront preparing a Stripe checkout with two open tabs?” A hypothetical example might start with two copies of an order, show when the storefront checks for unsaved delivery dates, and end with the confirmed order ready for checkout. The app does not perform a transaction or contact the named service.

1. Open the numbered steps list to see the trigger, what happens in order, and the result. Select a step to highlight it. Click a linked step to read its source replies or jump to that concept on the map.
2. Ask a follow-up with **Example** selected. Return to **Overview** or **Details** to start a separate example. The history button reopens earlier questions and their original diagrams, even after a refresh.
3. The selected CLI receives the question, the diagram, the selected path, the conversation text and cited paths represented by this picture, and the active example for follow-ups. It receives no additional patches or images. Refresh first to include newer replies. Example history lasts as long as its chat.

### Add screenshots to a Codex question

1. Select **Codex** and open a diagram thread. Press **Control-Shift-Command-4** and drag to copy a region of the screen. Paste it into the question field with **Command-V**. You can also use the paperclip or drop local images on the conversation.
2. Click a thumbnail to inspect the image. Attach up to four images. Add a question or leave it blank to ask how the new images relate to the selected change.
3. Choose **Ask Codex**. The thumbnails above the field show which images will accompany your next question. Remove one with **×** to stop sending it. Earlier messages and answers remain in the thread. Right-click a thumbnail to copy it again.

Images are available in Codex threads. Claude Code uses text only. The app accepts PNG, JPEG, HEIC, HEIF, TIFF, WebP, GIF and BMP. It uses the first frame, scales the longest edge to at most 2,560 pixels and encodes the result as PNG. Crop large screenshots to make small text easier to read.

## Access and data handling

- The app reads from GitHub.com until you explicitly confirm a draft status change, review, merge, branch update or resolution push. The GitHub CLI keeps its original permissions. To enforce a narrower grant on GitHub, create a [fine-grained token](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens) for **Only select repositories** with [Pull requests](https://docs.github.com/en/rest/pulls/pulls) set to **Read-only** and default metadata access. For full maps in private repositories, also set [Contents](https://docs.github.com/en/rest/git/trees#get-a-tree) to **Read-only**. The app stores the token in macOS Keychain.
- In [Agent Inbox](agent-inbox.md), sending a review needs **Pull requests write**. Fetching the pilot coverage report needs **Actions read**. Requesting independent analysis sends the PR title, description, file names, counts and available patch excerpts to your chosen CLI.
- Eagle’s Eye builds its map from the GitHub tree without fetching source bodies. Generating a scenario also sends the inferred group names, component labels and numeric IDs to the harness. The complete tree stays out of the prompt.
- Selecting a PR reads file changes from GitHub. **Visualize**, **Regenerate** and **Run sample** send the PR title, description, file names, counts and available patch excerpts to the selected CLI over standard input.
- Tutor requests share the PR title and description, available patch excerpts and up to six recent lesson turns within 24 KiB. A selected topic adds diagram context and restricts patches to the files it cites. Chat history, attachments and unsent drafts stay separate.
- Highlighting stays local. **Ask** sends your selection, question, surrounding diagram text, PR title and description, plus file details and available patch excerpts for files cited by that part of the diagram. Follow-ups include the most recent complete exchanges from that thread that fit within 24 KiB. Older turns remain visible in the app. Apply your organization's code-sharing rules before using a model. Provider processing, retention and usage limits still apply.
- Pasting and previewing stay local. **Ask Codex** includes the active images, which can contain sensitive information. Review the thumbnails before sending. The app writes normalized copies with generic filenames in a private temporary folder for the request and removes the folder when it ends. It keeps sent images in memory with their thread.
- The app limits patch text to 12 KiB per file and 96 KiB per PR. GitHub can omit patches and returns at most 3,000 files. Requests that include patches are capped at 160 KiB. Large changes may have incomplete coverage. Verify model explanations and priorities against the actual code.
- The app requests a structured answer in a temporary directory with model action tools disabled. It validates referenced files and step dependencies before drawing native views. No generated scripts or HTML run in the app.

## Harness setup

Sign into Codex with `codex login` or Claude Code with `claude auth login`. The app searches PATH, Homebrew, `~/.local/bin` and standard Mac app locations. CLI options were checked with Codex 0.177.4 and Claude Code 2.1.345. If a request fails, confirm the CLI is current and signed in. A stale Claude session can require a fresh login.

## Keyboard shortcuts

**Help → Keyboard Shortcuts** shows the main controls from any style.

| Shortcut | Action |
| --- | --- |
| ⇧ ⌘ E | Explore sample PRs |
| ⌘ , | Manage GitHub |
| ⌘ R | Refresh open PRs |
| ⌘ I | Toggle [Agent Inbox and its review shortcuts](agent-inbox.md#keyboard-shortcuts) |
| ⌥ ⌘ , | Open Appearance |
| ⌘ F | Filter the visible inbox |
| ⌘ [ / ⌘ ] | Previous or next matching PR in any style |
| ⌃ ⌘ S | Toggle the sidebar |
| ⌘ D | Inspect changed files |
| ⇧ ⌘ D | [Open Diagram History](#save-a-diagram) |
| ⌥ ⌘ E | Open, resume or hide a diagram thread |
| ⌥ ⌘ T | Open or hide the Socratic tutor |
| ⌥ ⌘ G | Visualize the current chat or reopen its diagram |
| ⌥ ⌘ K | In Eagle’s Eye, pick an item to ask about. Return chooses the current item and Escape cancels. |
| ⌘ V | Paste text or attach a screenshot in the Codex question field |
| ⌘ Return | Confirm a review in the inbox composer. In the visualizer, submit the focused diagram edit, tutor answer or chat question. With the panels closed and the edit field unfocused, generate the selected view. |
| ⌘ 0 / ⌘ 1 | In Eagle’s Eye, show the system or zoom into the active component |
| ⌥ ← / → | Move between PRs in Sketchbook, operations in Eagle’s Eye or steps in other styles |
| ⌥ ⌘ P | Play, pause, resume or replay a sketch or Eagle’s Eye scenario |
| Escape | Hide the thread, cancel generation or close a sheet |

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| macOS blocks the download | Verify the checksum and [build the reviewed tag locally](#install-or-build). |
| A tool is missing | Install the CLI or check its location, then click **Check again** in Setup. A GitHub token works without the GitHub CLI. |
| A repository is missing | Check the account and token grant, then add the exact `owner/repo` name. Clear any inbox filter. |
| The map shows **PR files only** | Check Contents read access and use **Map → Rebuild repository map**. |
| Generation stops or a view is incomplete | Confirm the selected CLI is signed in. Check the changed files for missing or truncated patch excerpts. Large PRs can exceed the [input limits](#access-and-data-handling). |
| A merge or update fails | Refresh the PR and check its latest revisions, checks, approvals and repository permissions on GitHub. |

For a reproducible issue, choose **Help → Setup and Diagnostics → Copy diagnostics**. The report lists app and macOS versions, architecture and tool availability. Review it before [filing a report](https://github.com/ameya-deshmukh/superagent/issues/new/choose). Use fictional data in screenshots. Report sensitive problems through the [security policy](../SECURITY.md).

See [AGENTS.md](../AGENTS.md) for development and review guidelines.
