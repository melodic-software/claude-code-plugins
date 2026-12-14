---
bump: patch
---

### Changed

- **`setup` reports writes from their result instead of re-reading after each one.** `Set-ApprovalState` returns `Changed` for the target file and the Edit or Write tool result confirms an overlay edit, so `apply` and `picks` report that. `picks` still re-reads `mutes.json` and `approvals.json` after an error that can leave earlier picks written.
- **`audit` states the scheduled run's time limit.** A `--scheduled` run under the Task Scheduler wrapper is killed at the wrapper's `-TimeoutSeconds` (default 5400 s, 90 minutes); the skill now says so, so the research step can be planned to finish inside it.
