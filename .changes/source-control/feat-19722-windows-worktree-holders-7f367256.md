---
bump: minor
---

### Added

- `worktree-reap.sh` now runs under Windows bash. It reads every native process's executable path and command line through PowerShell's `Win32_Process` and keeps a worktree either one names; it still refuses with exit 3 when that query reads no process. Before each removal it renames the worktree with `git worktree move` and keeps the worktree when Windows refuses the rename, which it does while any process has its current directory or an open file inside it. A dry run does not rename.

### Fixed

- `worktree-include.sh diff --worktree-only` hashes every carried file instead of trusting the index stat check, so a same-size edit with a preserved modification time reads MODIFIED under Git for Windows too, and the reap keeps that worktree. `sync-back` re-hashes each file it copies into the manifest for the same reason.
- `worktree-reap.sh` under Windows bash compares worktree paths in one form (`cd -P`, since `realpath -e` keeps `/tmp/x` and `C:/.../x` apart), and strips the carriage return Windows `jq` prints, so a `worktree_reap_after_hours` setting and the plugin-record count read correctly there. A worktree whose directory is gone is matched to its root through its parent directory, so it is still recorded `keep missing`.
