---
bump: patch
---

### Fixed

- `/playwright:setup` names the optional `playwright.yaml` team file instead of saying the plugin owns no consumer-project configuration, and its artifact-directory check says captures go to the resolved artifact directory, with only path-less captures and traces landing in `.playwright-cli/`.
- `/playwright:playwright`'s run-code reference points media emulation at the `set-*` and `clear-*` CLI commands, matching its own routing table.
- The README no longer gives the wrapper skill's line count as a fixed number.
