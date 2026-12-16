---
bump: minor
---

### Added

- Unattended `scripts/worktree-cleanup.sh` sharing settings (`worktree_held_release_days` defaulting to `worktree_stale_days`), host lock, 4-source fail-closed in-use checks (Claude Code, Codex, Antigravity, running processes), non-mutating age computation, decision rubric, and nested-repo-safe recovery archiving with `worktree-reap.sh`.

### Changed

- Parallelized `landed-work.sh` with stranded-only peer detection and `GIT_NO_LAZY_FETCH=1`, updated `worktree-claim.sh stale` to ignore the calling session transcript, added `--skip-dry-run` to `reap-orphaned-plugin-records.sh`, and refreshed `skills/worktree/context/cleanup.md`.
