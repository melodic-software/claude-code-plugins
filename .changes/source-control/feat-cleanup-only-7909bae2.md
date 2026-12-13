---
bump: minor
---

### Added

- `worktree-reap.sh --cleanup-only` keeps undecided work and prior verdicts. It only removes unlocked, clean checkouts whose commit is in the advertised default branch and retains branch refs, recovery data and plugin records.
