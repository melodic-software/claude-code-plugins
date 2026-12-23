---
bump: patch
---

### Fixed

- **`handoff`**: filling or amending a handoff waits up to a second when another program briefly holds one of its files open on Windows, instead of failing. When a failed write cannot be fully undone, the error names each file that still has the new content instead of saying nothing was written.
- **`audit-sessions`**: the session store and its reports are flushed to disk before they replace the old file, and a failed update of the run's diagnostics record leaves no temporary file behind. The first collect after this update reads every session again once.
