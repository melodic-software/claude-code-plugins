---
bump: minor
---

### Security

- `settings-write-ask` now denies Write, Edit, MultiEdit and NotebookEdit into git hooks (`.git/hooks/`, a git directory's `hooks/`, `.githooks/`, `.husky/`, the repository's or global `core.hooksPath`) and git config files (`.git/config`, `config.worktree`, `~/.gitconfig`, `~/.config/git/config`, `$XDG_CONFIG_HOME/git/config`). It normalizes the path, resolves symlinks first, and parses `core.hooksPath` the way git does. This is the file-tool side of the Bash route `block-no-verify` covers. Its row now blocks when the hook cannot run. Settings-file behavior is unchanged.
