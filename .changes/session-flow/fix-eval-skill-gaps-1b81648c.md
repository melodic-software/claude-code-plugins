---
bump: patch
---

### Fixed

- `handoff` puts the temporary file list for a pause commit in the save-point folder, not in a temp directory where the write can be refused, and deletes it after the commit. The prompt-only path does the same and still writes no save-point.
