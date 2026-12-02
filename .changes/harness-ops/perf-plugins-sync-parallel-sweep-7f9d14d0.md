---
bump: patch
---

### Changed

- `plugins sync` runs its user-scope updates four at a time on Claude Code 2.1.330 or later, then re-reads the registry and reruns alone each update whose concurrent write was lost. An older or unreadable CLI version keeps the serial sweep. The digest's `cli.seconds` counts a parallel sweep once for its whole run.

### Fixed

- report a user update whose record did not move

  After the post read, a user-scope update the CLI reported as done, or a
  user-scope rollback, whose record is still at the old version is a failed row. A failed
  re-read after the sweep can no longer list a lost write as updated, and an
  --only-install re-entry reports it once.
