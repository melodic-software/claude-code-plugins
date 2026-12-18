---
bump: minor
---

### Added

- Unattended `scripts/worktree-cleanup.sh` sharing settings (`worktree_held_release_days` defaulting to `worktree_stale_days`), host lock, 4-source fail-closed in-use checks (Claude Code, Codex, Antigravity, running processes), non-mutating age computation, decision rubric, and nested-repo-safe recovery archiving with `worktree-reap.sh`.

### Changed

- `worktree-reap.sh` now holds a landed worktree with leftover files for `worktree_held_release_days`, which defaults to `worktree_stale_days` (14) instead of 30.
- `worktree-reap.sh` now removes detached, dirty and unlanded worktrees untouched for `worktree_stale_days`, with `--force` when dirty, and deletes their branches after writing a `refs/reaped/` recovery ref and archive.
- `worktree-reap.sh` now removes a landed, clean worktree whose remote branch still exists once it passes the age check, instead of keeping it as `remote-not-gone`.
- `worktree-reap.sh` exits 3 and removes nothing when the in-use check cannot cover every source.
- `worktree-reap.sh` and `worktree-cleanup.sh` reach `ssh://` remotes with the user's global or system `core.sshCommand` instead of plain `ssh`; a repository's own setting stays ignored.
- The in-use check reads only the arguments of a non-dumpable process such as `ssh-agent`, and prints an `in-use: partly checked:` line naming it.
- Parallelized `landed-work.sh` with stranded-only peer detection and `GIT_NO_LAZY_FETCH=1`, updated `worktree-claim.sh stale` to ignore the calling session transcript, added `--skip-dry-run` to `reap-orphaned-plugin-records.sh`, and refreshed `skills/worktree/context/cleanup.md`.
