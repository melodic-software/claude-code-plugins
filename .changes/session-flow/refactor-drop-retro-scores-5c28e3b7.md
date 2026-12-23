---
bump: minor
---

### Removed

- `/session-flow:retro` session and quick modes no longer give a session numeric scores or write a score history file. The findings, evidence and recommendations stay. `ci-runs` still scores each CI lane run and keeps a history per lane.

### Changed

- `/session-flow:audit-sessions trends` reads the CI lane history and delivery metrics only. An existing per-project score file is left in place and no longer read.
