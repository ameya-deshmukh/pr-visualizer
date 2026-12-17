# Security policy

## Report a vulnerability privately

Use **Security → Advisories → Report a vulnerability** on [this repository](https://github.com/ameya-deshmukh/superagent/security/advisories) when available. If the button is unavailable, open an issue titled **Private security contact requested** with no technical details and wait for a private reporting channel. Never post exploit details, tokens, repository contents or unredacted logs in an issue.

Include the app and macOS versions, the affected feature, expected behavior, actual behavior and a minimal reproduction with fictional data. Tell us whether the issue involves an unexpected network request, disclosure, command execution or repository write. The current release is the target for fixes. Older preview builds have no separate support branch.

## Data and access boundaries

| Operation | What crosses the boundary |
| --- | --- |
| Connect and browse | GitHub.com receives authenticated API requests. The picker can enumerate accessible repository names. Only selected repositories load open PRs. GitHub’s avatar host may receive a profile image request. |
| Browse Agent Inbox | The app polls GitHub for open PRs, checks and review activity. For eligible PRs it downloads a bounded Actions artifact and checks the digest and revision before reading line counts. A PR can change the workflow or tests that produced them. Treat counts, author briefs and reported agent names as untrusted evidence. |
| Request independent analysis | The selected CLI receives the PR title, description (including hidden comments), file names, counts and bounded patch excerpts. Opening a brief or following a citation makes no model request. |
| Confirm a review | GitHub receives the displayed event, reviewed head SHA and previewed body. **Looks good** and **Needs changes** include the verdict and any selected reason alongside the note. **Comment** sends the note alone. On a public PR anyone can read it. Keep secrets and private routing information out of the PR description and review. |
| Build a map | GitHub supplies default-branch paths. The app derives component labels locally and saves the map in preferences for that account and repository. |
| Visualize or run a sample | The selected CLI receives the PR title, description, changed file names, counts and bounded patch excerpts. Eagle’s Eye also includes inferred component names and IDs. |
| Update a diagram | The same CLI request also includes the current diagram and your edit instruction. Chat messages, screenshots and tutor answers stay separate. Undo runs locally. |
| Ask about a diagram | The CLI receives the question, selected content, diagram context, cited file excerpts and recent turns. For Codex, active images travel with the question. |
| Visualize or refresh a chat | The CLI receives the thread title, every completed question and reply, and their cited paths. Messages may quote code. No additional patches are attached. Resending earlier Codex screenshots requires an explicit choice. Copy image writes the diagram to the system clipboard. |
| Ask for a chat example | The CLI receives the example question, the diagram and selected path, the text and file references from the replies covered by that diagram, and the active example for follow-ups. The app sends no screenshots or additional patches and makes no calls to the service described in the example. Style changes, playback and history use in-memory data. |
| Resolve with Codex | Git fetches objects into a private temporary bare repository. Codex receives the title, file paths, conflict blocks and nearby lines. Only the app assembles a commit after a separate push confirmation. |
| Confirm a GitHub action | The app rechecks the account and reviewed revision. GitHub enforces repository permissions and branch protections. Confirming a squash, updating a branch and publishing a proposed fix are separate actions. |

Opening samples and switching styles do not make model requests. **Run sample** does. A local CLI may send data to its provider. Review your organization’s data policies before using a harness, especially for images or sensitive patches. Treat every generated description and proposed edit as unverified.

## Local storage

- Fine-grained tokens go in macOS Keychain. Disconnect removes the saved app token. GitHub CLI keeps its own credentials. Start with access to specific repositories and grant writes only when needed.
- Preferences include your account name, repository choices, layout, harness and locally inferred maps. Removing a repository or disconnecting clears its cached map.
- Under `~/Library/Application Support/PR Visualizer/`, `Inbox/` stores snoozes and `Feedback/` holds review metadata, a body digest, optional routing details and delivery files. The journal and outbox omit the review text. These files survive disconnect and are accessible to processes running as your Mac user. Only grant trusted local agents access. See the [feedback contract](docs/agent-inbox.md#private-feedback-on-this-mac).
- **Save snapshot** and per-PR auto-save write rendered PNG images and indexing metadata to `~/Library/Application Support/PR Visualizer/Diagrams/history.sqlite`. Auto-save starts off. Images may contain sensitive text. They survive disconnect and are accessible to processes running as your Mac user. Use **Diagram History** to delete them while the repository is selected.
- The app keeps active PRs, conversations and editable diagrams in memory. It stages normalized images, schemas and temporary Git data for the corresponding operation. An abrupt exit can interrupt cleanup. The CLIs and their providers have separate data policies.
- The model requests use restricted tools and structured output. The app renders native views and does not run PR code. A conflict resolution may change code that runs later in CI. Review each edit and the resulting checks.

## Download integrity

Use the [release page](https://github.com/ameya-deshmukh/superagent/releases/latest) and compare the DMG with the supplied SHA-256 checksum. A matching checksum confirms the file matches the published digest. The current Apple silicon build uses ad-hoc signing and lacks Apple notarization. If macOS blocks it, build from a reviewed source tag using [the build instructions](CONTRIBUTING.md).
