# superagent in pictures

[Home](../README.md) · [User guide](guide.md) · [Five views](#sketchbook) · [Inside a component](#inside-a-component) · [Questions](#questions) · [Review queue](#review-queue) · [Setup](#setup)

The examples use fictional repositories, people and changes. Try the draft sync PR in **Help → Explore Sample PRs**. GitHub responses, review previews and coverage in these examples are simulated.

## Agent Inbox

Press **⌘I**. The author says two tabs can save in the same millisecond. The change passed CI, but the coverage report shows a missed line in the receiving tab. Open that line and check how the editor handles equal timestamps.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/inbox-pilot-dark.webp"><img src="images/inbox-pilot-light.webp" width="100%" alt="Five PRs in the queue. The selected PR has two citations and a missed line."></picture>

| Find an action with ⌘K | Choose a view with V |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/inbox-commands-dark.webp"><img src="images/inbox-commands-light.webp" alt="Keyboard commands for moving, reviewing and viewing evidence."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="images/inbox-styles-dark.webp"><img src="images/inbox-styles-light.webp" alt="Five visual styles and their number keys."></picture> |

## Appearance

**⌥⌘,** opens [Appearance](guide.md#personalize-the-workspace). Compare the same inbox with a compact right sidebar in Iris and a frosted left sidebar in Lagoon.

| Compact · Iris | Frost · Lagoon |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/compact-dark.webp"><img src="images/compact-light.webp" alt="Iris accent and a compact sidebar on the right."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="images/frost-dark.webp"><img src="images/frost-light.webp" alt="Frosted controls with the Lagoon accent."></picture> |

## Sketchbook

**Will both tabs show Tuesday?** In the first row, saving the draft updates storage but leaves the other tab on Monday. In the second, a broadcast wakes the other tab. The interesting exception is someone typing a different date there.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/sketchbook-dark.webp"><img src="images/sketchbook-light.webp" width="100%" alt="A before-and-after sketch of a save in Tab A and the result in Tab B."></picture>

[Light](images/sketchbook-light.webp) · [Dark](images/sketchbook-dark.webp)

## Eagle’s Eye

**Where can the update go wrong?** Follow the save from the editor through storage and a channel to the other window. The same repository map stays in place between runs. Click a component to follow the handoffs inside it.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/eagle-dark.webp"><img src="images/eagle-light.webp" width="100%" alt="The draft sync system has four groups with components for the editor, drafts, sync and the other window."></picture>

[Light](images/eagle-light.webp) · [Dark](images/eagle-dark.webp)

Try **Point & ask** (⌥⌘K) while playback is on **Tab A**. Pick **Revision guard** to see which run checks for conflicts. **Go deeper** drafts a question you can edit before sending. [Try the example](guide.md#asking-about-a-specific-component).

## Change map

**Which changes depend on each other?** Stamping each draft with a time makes two decisions possible. One tab can send the update, and the other can check whether it should accept it. The paths meet at a conflict test.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/flow-dark.webp"><img src="images/flow-light.webp" width="100%" alt="Stamp drafts connects to Send updates and Protect edits. Both lead to Test conflicts."></picture>

[Light](images/flow-light.webp) · [Dark](images/flow-dark.webp)

## Impact

**Where should I start reviewing?** In this example, the first thing to check is the guard protecting unsaved work. The priority is a review suggestion. The length of the bar shows the number of referenced files.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/impact-dark.webp"><img src="images/impact-light.webp" width="100%" alt="Protect edits has high review priority and cites three files."></picture>

[Light](images/impact-light.webp) · [Dark](images/impact-dark.webp)

## Walkthrough

**What could I test?** Follow the save in four steps. The first one raises a precise question about ordering. What if two tabs save during the same millisecond?

<picture><source media="(prefers-color-scheme: dark)" srcset="images/walkthrough-dark.webp"><img src="images/walkthrough-light.webp" width="100%" alt="The first walkthrough step explains how timestamps order updates and where they can tie."></picture>

[Light](images/walkthrough-light.webp) · [Dark](images/walkthrough-dark.webp)

## Inside a component

A second example follows a PDF preview job that arrives after its browser session closes. In Eagle’s Eye, select **Map → Play sample run**. These two silent clips show the [system overview (MP4)](https://github.com/ameya-deshmukh/superagent/releases/download/v0.9.0/Eagles-Eye-Sample.mp4) and [component playback (MP4)](https://github.com/ameya-deshmukh/superagent/releases/download/v0.9.0/Eagles-Eye-Deep-Dive.mp4).

| 1 · Follow the job | 2 · Open Browser |
| --- | --- |
| ![A watchdog closes the browser while a PDF job is in the queue.](images/eagle-system.png) | ![The session pool actor passes the request to a browser backend that sees an empty handle.](images/eagle-inside.png) |
| A watchdog closes the session. Job 42 is still in the queue. | The browser backend treats an empty handle as a first launch. |

**3 · Compare the decision.** Choose **Browser backend**. The old path can start Chromium again. The new path records that the session closed before releasing its handle.

![The before and after paths diverge at admit request. One launches Chromium and the other rejects the job.](images/eagle-compare.png)

**4 · Check the outcome.** The pool receives `SessionClosed`. The dashed steps show the operations Chromium skipped. This is an illustrated simulation. Verify the behavior in code and tests.

![A closed session rejects job 42. Chromium stays stopped and the pool receives an error.](images/eagle-after.png)

## Questions

**What if someone is typing in the second tab?** Click the broadcast or highlight a phrase. Each selection gets its own thread. Follow-up answers link back to the relevant patches.

![A two-turn thread asks how Tab B learns of an update and what happens to its unsaved work.](images/diagram-thread.png)

| Bring a screenshot | Check the evidence |
| --- | --- |
| ![A screenshot is attached to a question in the Codex thread.](images/image-chat.png) | <picture><source media="(prefers-color-scheme: dark)" srcset="images/patch-dark.png"><img src="images/patch-light.png" width="100%" alt="The receive handler checks for dirty edits, a matching draft ID and a newer timestamp."></picture> |
| Paste or drop images into Codex. The active thumbnails go with the next question. | Open `receive.ts` and find the guard for unsaved edits. Press **⌘D** to browse the changed files. |

### Chat diagrams

<picture><source media="(prefers-color-scheme: dark)" srcset="images/chat-dark.webp"><img src="images/chat-light.webp" width="100%" alt="A diagram of the reply separates saved updates from an unsaved Friday edit."></picture>

Choose [**Visualize chat**](guide.md#visualize-a-chat) to follow the conversation in its own window. In the tab-sync example, the diagram might show two paths. **Apply Tuesday** shows what happens when Tab B has no pending edits. **Keep Friday** shows why the same incoming change leaves a local draft alone. Select the decision to read the replies behind it.

Try the [checkout example](guide.md#ask-for-a-concrete-example) to put that decision in context. Switch from Sketchbook to Eagle’s Eye mid-playback to follow the same step in a different view.

Want to compare both pictures later? Use the clock in the chat diagram window to [save a snapshot](guide.md#save-a-diagram) of each style. Press **⇧⌘D** to see them together in the same thread.

<details>
<summary>Earlier design · Single-question preview</summary>

The first version displayed one answer below the diagram. The current thread keeps the conversation together so a reviewer can ask about the edge case next.

![The original explanation panel underneath the selected broadcast.](images/diagram-question.png)

</details>

## Review queue

Move between filtered PRs with **⌘[** and **⌘]**. The toolbar action follows the selected PR’s merge state. These screens use simulated GitHub responses.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/desk-dirty-dark.webp"><img src="images/desk-dirty-light.webp" width="100%" alt="A fictional repository inbox with a selected PR that needs conflict resolution."></picture>

| Update branch | Squash and merge |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/behind-dark.png"><img src="images/behind-light.png" width="100%" alt="An update will bring main into the PR branch."></picture> | ![The confirmation identifies the branches, revisions and destination before squash merging.](images/squash.png) |
| Bring the base into the PR branch, then let checks run again. | Check the destination and both revisions before confirming the merge. |

| Pending or failing checks | Blocked merge |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/unstable-dark.png"><img src="images/unstable-light.png" width="100%" alt="A warning suggests reviewing pending or failing checks on GitHub."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="images/blocked-dark.png"><img src="images/blocked-light.png" width="100%" alt="A blocked merge links to GitHub for required checks or approvals."></picture> |

The screenshots above show earlier versions of the status sheet. In 0.12.0, **Inspect failed check** can show the first failure and its location. The [inbox](agent-inbox.md#review-a-change) also shows requested reviews and offers **Mark ready** on eligible drafts.

### Resolve a conflict

<picture><source media="(prefers-color-scheme: dark)" srcset="images/dirty-dark.png"><img src="images/dirty-light.png" width="580" alt="The conflict sheet explains what will be shared with Codex before requesting a resolution."></picture>

For a supported same-repository conflict, review the [data sent to Codex](guide.md#work-through-a-pr-queue). Here, two branches add different settings. Compare each side with the suggested replacement. **Push resolution** requires a separate confirmation. A squash merge is a separate action too.

![One side adds retries and the other adds a timeout. The Codex proposal keeps both properties.](images/codex-preview.png)

### When GitHub is slow

**Stop waiting** releases the sheet. GitHub may still finish the request. Refresh and check the remote PR before deciding what to do next.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/waiting-dark.png"><img src="images/waiting-light.png" width="580" alt="A simulated request is in progress with Stop waiting available."></picture>

## Setup

| Check your Mac | Find a shortcut |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/setup-dark.webp"><img src="images/setup-light.webp" width="100%" alt="The setup sheet shows the three detected CLIs and a link to offline examples."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="images/shortcuts-dark.webp"><img src="images/shortcuts-light.webp" width="100%" alt="The Help panel lists keyboard controls for navigation, playback and questions."></picture> |

**⇧⌘E** opens the sample browser alongside your own workspace. Explore three examples and all five views offline. **Run sample** and **Ask** use the selected CLI.

<picture><source media="(prefers-color-scheme: dark)" srcset="images/samples-dark.webp"><img src="images/samples-light.webp" width="100%" alt="The Sample PRs tab in Help shows the draft sync example with a style picker."></picture>

| Connect GitHub | Choose repositories |
| --- | --- |
| <picture><source media="(prefers-color-scheme: dark)" srcset="images/connect-dark.webp"><img src="images/connect-light.webp" width="100%" alt="Connect with an existing GitHub CLI login or a fine-grained token."></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="images/picker-dark.webp"><img src="images/picker-light.webp" width="100%" alt="The example account selects two repositories to load into the inbox."></picture> |

[Get the latest release](https://github.com/ameya-deshmukh/superagent/releases/latest) · [Set up GitHub and a CLI](guide.md#first-run) · [Read about permissions](../SECURITY.md)
