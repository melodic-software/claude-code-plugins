---
bump: minor
---

### Added

- A repository can name its own regenerable folders for the daily worktree reaper with `worktree_regenerable_folders` in `docs/conventions/source-control.yaml`, read from the default branch. Files under those folders do not hold a worktree. A name holds only letters, digits, `.`, `_` and `-`; any other entry is skipped.
- Each `held-files` and `no-manifest` review row in the reaper's run file records `held_age_days`: days since the newest held file last changed. `worktree-held-files.sh --newest-ctime` reports that time. A `no-manifest` row now runs the held-file check too, including when its verdict comes from the cache.
