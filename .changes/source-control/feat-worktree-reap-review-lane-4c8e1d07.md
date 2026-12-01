---
bump: minor
---

### Added

- `scripts/worktree-review-lane.sh` judges the daily worktree reaper's `stranded` and `carried-edited` review rows unattended, oldest last commit first, at most `worktree_review_cap` (default 25) per run. Each worktree gets its own read-only `claude -p` judge, run from outside the worktree with Read, Grep and Glob only, under `dontAsk`, with no session saved and a 10-minute timeout. The judge answers `release` or `keep` with a reason. The lane writes each verdict to `verdicts/<sha256 of path>.json` beside the reaper's log, keyed to the worktree's HEAD, review reason, index, tracked diff, held files and carried-file diff. It skips rows with uncommitted changes, an operation in progress or a live lock, and never judges `held-files`, `no-manifest` or `unknown-work` rows. A usage limit or any other judge error stops the run, and the lane appends a status line to the run file that the report prints. A `keep` is judged again when the worktree changes or after `worktree_review_recheck_days` (default 14).
- The reaper removes a `stranded` or `carried-edited` row as `remove released` when a release verdict, at most 30 days old, still matches the worktree's key. Every removal-time check runs first, including the recovery ref and archive, and the key is re-read after each held-file check. A stranded row with uncommitted changes and an `unknown-work` row are never released, and a path with a release verdict skips the verdict cache. The report counts consumed releases.
