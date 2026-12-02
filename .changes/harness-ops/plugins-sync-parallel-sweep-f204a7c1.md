---
bump: minor
---

### Changed

- `plugins sync` runs its user-scope updates four at a time on Claude Code 2.1.330 or later, then re-reads the registry and reruns alone each update whose concurrent write was lost. An older or unreadable CLI version keeps the serial sweep. The digest's `cli.seconds` counts a parallel sweep once for its whole run.
