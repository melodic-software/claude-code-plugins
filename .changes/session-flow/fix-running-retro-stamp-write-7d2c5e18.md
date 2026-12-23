---
bump: patch
---

### Fixed

- **`running-retro`**: adding the plugin usage line to a ledger waits up to a second when another program briefly holds the ledger open on Windows, instead of skipping the line. The ledger keeps its file permissions.
