---
bump: patch
---

### Fixed

- **`/playwright:setup` names the optional `playwright.yaml` team file** instead of saying the plugin owns no consumer-project configuration.
- **`/playwright:setup`'s artifact-directory check matches the main skill.** Captures go to the resolved artifact directory; only a capture given no path, and every trace, lands in `.playwright-cli/`.
- **`/playwright:playwright`'s run-code reference points media emulation at the `set-*` and `clear-*` CLI commands**, matching its own command reference.
