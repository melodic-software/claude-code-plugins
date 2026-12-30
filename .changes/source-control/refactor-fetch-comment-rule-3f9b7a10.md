---
bump: minor
---

### Added

- `worktree-reap.sh` can remove or rename the clones of archived and renamed repositories. It does so only when `WORKTREE_RETIRED_CLONES_ROOT` names the folder of your clones, and only for a clone that GitHub can give back completely.

### Changed

- A program that only watches the files of a worktree no longer counts as use of it.
