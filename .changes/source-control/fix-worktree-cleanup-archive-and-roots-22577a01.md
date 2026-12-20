---
bump: patch
---

### Fixed

- Archive aged non-empty unregistered folders and loose files under worktree roots to `<state>/reaped/unregistered/` (30-day retention, fail-closed on archive error or concurrent change) before `worktree-cleanup.sh` removes them, while removing empty directories and verified `.git`-only husks atomically via `rmdir`.
- Enforce root scoping (`--root`, `--extra-scan-root`, and discovered nested `.work/` repositories) in `worktree-cleanup.sh` so linked worktrees outside configured roots are never evaluated or deleted unless `--repo-dir` explicitly widens scope.
- Report disallowed `http://`, `git://`, and `ext::` origin remote transports in `worktree-reap.sh` and `worktree-cleanup.sh`, document the transport restriction in `--help` and `cleanup.md`, and add the concrete next step for `NO-MANIFEST` rows from `worktree-include.sh diff --worktree-only`.

### Changed

- Share per-worktree fact gathering and the aged guard-skip predicate between `worktree-reap.sh` and `worktree-cleanup.sh` via `scripts/lib/worktree-reap-facts.sh`, backed by full rubric parity tests.
