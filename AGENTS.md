# Working on PR Visualizer

PR Visualizer is a native macOS reader for GitHub pull requests. Keep the app useful without a local checkout.

## Change process

- Make one focused change per branch. Open small pull requests with the user-visible change, test evidence, and any limitations. Name the parent PR when stacking changes. Keep generated output out of Git.
- Read nearby code before editing. Use Swift 6, SwiftUI and Apple frameworks. Prefer small, explicit types, structured concurrency, and dependencies that tests can replace. Keep navigation and presentation in PRVisualizer, services and data in PRCore.
- Keep state updates on the main actor. Cancel obsolete requests and check identity before presenting results. Keep network, subprocess and disk work off the UI thread.
- Run `swift build` and `Scripts/test` before review. Add offline regressions for new behavior and failure paths. For UI changes, check the packaged app at minimum window size, light and dark appearance, keyboard navigation and long labels. Include screenshots when helpful.

## Trust boundaries

- GitHub access is read-only. Fetch PR data only for selected repositories. Never post reviews, push changes, run a checkout or execute code from a PR.
- Never persist or log tokens, prompts, patches or model responses. Store personal access tokens only in Keychain. Keep authentication out of subprocess arguments and model input.
- Require an explicit generation action. Explain what goes to the selected model provider. Treat PR metadata, diffs and model responses as untrusted. Disable model tools, validate structured output, and render native views only.
- Do not send private PR content to live services in tests. Use fixture data. Keep demo content clearly labeled and separate from real repositories.
