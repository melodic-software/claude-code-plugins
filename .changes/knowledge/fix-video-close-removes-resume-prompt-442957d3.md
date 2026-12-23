---
bump: patch
---

### Fixed

- `video-digest`: closing a finished slice deletes `run-state/continuation-prompt.md`, so a completed slice no longer carries a stale resume prompt.
