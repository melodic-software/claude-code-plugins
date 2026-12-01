---
bump: minor
---

### Changed

- The daily worktree reaper's recovery archive now keeps build output (`bin`, `obj`, `dist`, `build`, `out`, `target`, `coverage`), so a hand-written file under one of those folders can be restored. Only when the archive would pass `worktree_recovery_max_archive_mib` is it written again without build output, so large build output never blocks a removal. Dependency caches and a repository's `worktree_regenerable_folders` stay out. `worktree-held-files.sh --print-build-output` lists the build-output names.
