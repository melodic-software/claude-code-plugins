---
bump: minor
---

### Added

- `SOURCE_CONTROL_GH` names the gh command that the PR watch (`monitor-poll.sh`), `check-ready-holds.sh`, `pr-worktree.sh` and `branch-update-signals.sh` run (default `gh`), so a machine can route their reads through a wrapper that logs calls or honors a rate-limit cool-down.
