---
bump: patch
---

### Fixed

- Report-only worktree discovery visits up to 65,536 directories across all configured roots. It still queues at most 32,768 directories, checks its deadline inside wide directories and reports incomplete scans when a limit is reached.
