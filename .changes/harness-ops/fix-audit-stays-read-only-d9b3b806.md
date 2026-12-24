---
bump: patch
---

### Fixed

- `/harness-ops:audit-performance` stays read-only when the same message asks it to time a hook by running it or to delete a folder. It does neither and names the command for each. Before, some runs ran the hook, and some deleted the folder.
