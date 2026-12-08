---
bump: patch
---

### Changed

- `/source-control:babysit-prs` now escalates `CHANGES_REQUESTED` and security/P1 findings in every tier, `autopilot` included.

### Fixed

- The setup and worktree skills now describe the convention resolver, the merged-PR lookup's gh call count, in-progress bisect, the reap's local-scope records, and the worktree skill's push and publish behavior as the scripts actually run them.
- Fixed babysit and config references that contradicted each other or the code: config-resolution now gives only the YAML grammar the scripts read, the Python-free degrade loop applies to the safe tier only, the degraded merge handoff command now includes --self-logins, and stale cross-references and history notes are gone.
- The commit and pull-request skills now agree on the current config file, the babysit-prs merge tiers, the fetch-logs flags, review-fix commits, approval pauses (human reviewer comments), resolved remotes instead of a hardcoded origin, and never stashing another session's work; `ready` no longer names an eval-only hold release script that does not exist.
