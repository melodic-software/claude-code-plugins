---
bump: minor
---

### Added

- Report worktree counts with Git for Windows. Empty, accessible Windows roots count as complete. Missing roots and incomplete scans fail. The report counts locked and external registrations without running cleanup.

### Fixed

- Count a registered worktree beneath another checkout when both Git pointers match. The inventory still stops at checkout boundaries and leaves nested worktrees in place.
