---
bump: patch
---

### Fixed

- The pull-request skill's human checkpoints now match monitor: the create-phase commit message, a CI fix with several viable approaches or below-HIGH confidence, human reviewer comments, and merges outside the auto-merge rule.
- The feedback-thread `check-paths` guard admits a new, untracked `.md` changelog fragment directly under `.changes/<plugin>/` when a kept thread, `pr_paths`, or `copy_paths` already covers that plugin, and still refuses edits to existing fragments and fragments for other plugins.
