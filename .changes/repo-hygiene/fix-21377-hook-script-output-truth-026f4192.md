---
bump: patch
---

### Fixed

- `/repo-hygiene:clean` git tier: a failed `git worktree prune` or `git gc --auto` prints `OpFailed: <op>`, and a fleet batch `pruned` row carries the child's `RemoteUnreachable:` and `OpFailed:` lines.
- `/repo-hygiene:clean` tree batch: a `done` reason names a failed fetch and restored tracked files, and an unexpected child exit records `blocked` with the tree state unverified and the child output shown.
- `/repo-hygiene:clean` tree dry run prints `PlannedCleanCount: <n>`, and a preview cut at 200 paths says how many more were not shown.
