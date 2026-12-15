---
bump: patch
---

### Fixed

- `handoff` puts the temporary file list for a pause commit in the save-point folder, not in a temp directory where the write can be refused, and deletes it before the save-point is written. The prompt-only path does the same and still writes no handoff file. Each listed path is read literally and an empty list stages nothing. A last check before the commit refuses when a listed file is not staged or a file outside the work is, and the `wip_commit` descriptions name that refusal.
