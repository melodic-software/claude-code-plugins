---
bump: patch
---

### Fixed

- The setup and worktree skills now describe the convention resolver, the merged-PR lookup's gh call count, in-progress bisect, the reap's local-scope records, and the worktree skill's push and publish behavior as the scripts actually run them.
- Fixed babysit and config references that contradicted each other or the code: config-resolution now gives only the YAML grammar the scripts read, security/P1 and human CHANGES_REQUESTED escalate in every tier, the Python-free degrade loop applies to the safe tier only, the degraded merge handoff command now includes --self-logins, and stale cross-references and history notes are gone.
- The commit and pull-request skills now agree on the current config file, the babysit-prs merge tiers, the fetch-logs flags, review-fix commits, approval pauses (attended commit-message review, human reviewer comments), resolved remotes instead of a hardcoded origin, and never stashing another session's work.
