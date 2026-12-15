# Settings-write guard

The `settings-write-ask` checkpoint returns `permissionDecision: "deny"` when a **file-editing
tool call** (`Write`, `Edit`, `MultiEdit`, `NotebookEdit`) targets a file that configures or runs
code in later sessions, in every session and permission mode, so no such edit waits on a prompt
nobody may answer. The reason tells the agent to show the owner the file and the exact change to
make themselves. It matches:

- the settings files Claude Code reads: `settings.json` and `settings.local.json` in the user
  settings directory (`CLAUDE_CONFIG_DIR`, else `~/.claude`), `settings.json` and
  `settings.local.json` in `.claude/` under the project directory or the session's working
  directory, `settings.local.json` at the main checkout's root, plus `managed-settings.json` and
  `managed-settings.d/` drop-ins in the managed system directory;
- deployed hooks and plugin code: `hooks/` in the user settings directory, `~/.config/agent-hooks/`
  (`XDG_CONFIG_HOME` when set), the installed plugin cache `plugins/cache/`, the marketplace clones
  `plugins/marketplaces/`, `plugins/installed_plugins.json`, `plugins/known_marketplaces.json`, and
  any `hooks` folder under `plugins/data/`;
- git hooks and git config: `.git/hooks/`, the `hooks/` and `config` of any git directory (a bare
  repository, a separate git dir, a linked worktree's common dir), `.githooks/`, `.husky/`, the
  repository's or the global `core.hooksPath`, `.git/config`, any `config.worktree`,
  `~/.gitconfig` and `~/.config/git/config`.

The path is normalized (`..`, `//`, a leading `~/`) and resolved through symlinks before it is
matched. A fixture or example named `.claude/settings.json` elsewhere is not matched, nor is a
project's own `hooks/` source folder such as `plugins/<name>/hooks/` or `src/hooks/`.

The `block-claude-config-write` guard on the `Bash|PowerShell` row denies a shell write into the
same Claude Code files: the settings files, `hooks/`, `~/.config/agent-hooks/`, the plugin cache,
the marketplace clones, `installed_plugins.json`, `known_marketplaces.json` and plugin data `hooks`
folders.

- **Writers it reads:** redirects, `tee`, `cp`, `mv`, `install`, `ln` (its source too), `rsync`,
  `dd of=`, `sed -i`, `sort -o`, `chmod`, `rm`, `curl -o`, `tar -x -C`, `find -delete` and
  `find -exec`, `git checkout` and the other git commands that change files, `claude plugin
  disable|uninstall` and `claude config set`. PowerShell: `Set-Content`, `Add-Content`, `Out-File`,
  `Copy-Item`, `Move-Item`, `New-Item` (including links) and `Remove-Item`.
- **Any other command** whose operand names a protected path is denied unless it is a known reader
  (`cat`, `jq`, `grep`, `head`, `diff`, `ls`, `Get-Content` and similar).
- **Paths:** it expands `~`, `$HOME`, `$env:USERPROFILE`, braces, `for` loop values and variables
  the command assigns. It follows `cd`, `cd -`, `pushd`/`popd` and `Set-Location`, and resolves
  symlinks already on disk. A glob is matched as a pattern.
- **Fails closed:** a target it cannot resolve (an unknown variable, `$(...)`, `Join-Path`, an
  unknown directory after `CDPATH`) is denied when the command names a protected location. So is an
  interpreter (`python`, `node`, `perl` and others) whose inline code names one, whether it reads or
  writes.
- **Passes:** reads (`cat`, `jq`, `grep`, `Get-Content`, copying a file out, a `tar` backup),
  running a deployed hook, `chezmoi apply`, and prose that only mentions a path.

Git hooks and git config files on the shell route belong to `block-no-verify`.

Kill switch for both: the `settings_write_ask_enabled` plugin option.

- **Pointer:** where Claude Code keeps each settings file:
  [settings § Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
  and
  [§ Where Claude Code keeps the local file in a git repository](https://code.claude.com/docs/en/settings#where-claude-code-keeps-the-local-file-in-a-git-repository);
  for managed files,
  [managed settings § Where each mechanism stores the policy](https://code.claude.com/docs/en/managed-settings#where-each-mechanism-stores-the-policy).
- **As of:** 2026-10-11.
- **Recheck trigger:** any of these sections moves a settings file or adds one.

It is a checkpoint, not a guarantee: `disableAllHooks` turns it off with every other hook.

- **Pointer:** [settings reference § `disableAllHooks`](https://code.claude.com/docs/en/settings-reference#disableallhooks).

**What it does not see.** Both hooks read tool names, file paths and command text, not the file
on disk. These routes change a protected file without a deny:

- A program that writes the file from code the command does not show: a script file the agent ran,
  or a path the program builds at run time. A PreToolUse hook reads only the call's own text.
- A tool that renders configuration into place from a source elsewhere, such as `chezmoi apply`.
  Its own process writes each target, not the agent's file or shell tool, so no PreToolUse hook
  sees those writes. That write is a legitimate action by another program, inside the session or
  outside it.
- A command the owner runs with the `!` prefix. It runs without going through Claude, so it is not
  a tool call.

- **Pointer:** [interactive mode § Shell mode with `!` prefix](https://code.claude.com/docs/en/interactive-mode#shell-mode-with-prefix)
  ("Run shell commands directly without going through Claude"); [hooks](https://code.claude.com/docs/en/hooks)
  ("PreToolUse runs when Claude calls a tool").

Claude Code's `ConfigChange` hook event fires on a settings change whatever wrote the file, but it
reacts after the write rather than asking before it. That is a different control from this one,
and this plugin does not register it.

- **Pointer:** [hooks § ConfigChange](https://code.claude.com/docs/en/hooks#configchange) and
  [§ ConfigChange decision control](https://code.claude.com/docs/en/hooks#configchange-decision-control);
  for what a PreToolUse matcher filters on,
  [hooks § Matcher patterns](https://code.claude.com/docs/en/hooks#matcher-patterns).

**Decision: the shell lane is added, superseding #3864.** #3864 left shell writes out because a
separate `Bash|PowerShell` hook would spawn on every shell call under the
[hook-budget](../../../docs/contracts/hook-budget/README.md) ceiling. An agent able to `cp` over a
deployed guard hook, or over the settings that register it, can switch its own guards off, so the
lane is now required. `block-claude-config-write` runs inside the existing `run-guards.sh` row and
reads the command parse that row already makes, so it starts no process of its own. It reads
command text, so it still cannot claim every write (see the routes above).
