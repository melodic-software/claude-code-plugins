---
bump: minor
---

### Security

- An agent can no longer replace its own guard hooks or the settings that register them through Bash or PowerShell. The new `block-claude-config-write` guard on the Bash and PowerShell rows, and on skill-injected commands, denies a shell write into the user and project Claude Code settings files, `~/.claude/hooks/`, `~/.config/agent-hooks/`, the installed plugin cache, the marketplace clones, `installed_plugins.json`, `known_marketplaces.json` and any `hooks` folder under `~/.claude/plugins/data/`. It reads redirects and the common writers (`tee`, `cp`, `mv`, `install`, `ln`, `rsync`, `dd of=`, `sed -i`, `chmod`, `rm`, `find -exec`, `git checkout` and others) and the matching PowerShell cmdlets. Any other command whose operand names one of these paths is denied unless it is a known reader. It expands `~`, `$HOME`, `$env:USERPROFILE`, braces, globs and assigned variables, follows `cd`, `cd -` and `pushd`, and resolves symlinks. Reads stay allowed. The `settings_write_ask_enabled` switch turns it off.
- `settings-write-ask` now denies Write, Edit, MultiEdit and NotebookEdit into the same Claude Code files, into git hooks (`.git/hooks/`, a git directory's `hooks/`, `.githooks/`, `.husky/`, `core.hooksPath`) and into git config files (`.git/config`, `config.worktree`, `~/.gitconfig`, `~/.config/git/config`). It normalizes the path and resolves symlinks first. `settings.local.json` in the user settings directory is now denied too, and the row now blocks when the hook cannot run.
