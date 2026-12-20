---
bump: minor
---

### Changed

- Adopt Artifact protocol v5: store ephemeral HTML views under `${CLAUDE_PLUGIN_DATA}/views/` keeping the newest 10 (never deleting the current run), and delete topic memory slices when their work closes.
