---
bump: minor
---

### Security

- An agent can no longer replace its own guard hooks or the settings that register them through Bash or PowerShell. The new `block-claude-config-write` guard on the Bash and PowerShell rows, and on skill-injected commands, denies a shell write into the user and project Claude Code settings files, `~/.claude/hooks/`, `~/.config/agent-hooks/`, the installed plugin cache and any `hooks` folder under `~/.claude/plugins/data/`. It reads redirects, `tee`, `cp`, `mv`, `install`, `ln`, `rsync`, `dd of=`, `sed -i`, `chmod`, `rm` and the matching PowerShell cmdlets. It expands `~`, `$HOME`, `$env:USERPROFILE` and assigned variables, and follows `cd`. Reads stay allowed. The `settings_write_ask_enabled` switch turns it off.
- `settings-write-ask` now denies Write, Edit, MultiEdit and NotebookEdit into the same Claude Code files, into git hooks (`.git/hooks/`, a git directory's `hooks/`, `.githooks/`, `.husky/`, `core.hooksPath`) and into git config files (`.git/config`, `config.worktree`, `~/.gitconfig`, `~/.config/git/config`). `settings.local.json` in the user settings directory is now denied too.
