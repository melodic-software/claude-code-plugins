---
bump: minor
---

### Added

- The daily worktree reaper now saves what it removes. Before each removal it writes `refs/reaped/<utc>/<branch>` at the analyzed commit and an archive of every untracked and ignored file outside the regenerable folders the hold rule skips (build output included), with a `MANIFEST.txt`, to the main checkout's `.work/reaped/` (or the reaper's state directory when `.work` is not ignored). It verifies the archive before removing. A failed write keeps the worktree as `recovery-failed`. An archive over `worktree_recovery_max_archive_mib` (default 1024) keeps it as `archive-too-large`, and less than `worktree_recovery_min_free_percent` (default 10) free space keeps it as `low-disk`. Refs older than 90 days and archives older than 30 days are deleted, and the run report shows their count and size.
- A `held-files` or `no-manifest` worktree whose held files have all gone unchanged for `worktree_held_release_days` (default 30) is removed as `remove aged`, after its files are archived. Such a row skips the verdict cache, so a cached `no-manifest` verdict cannot hold it back.
