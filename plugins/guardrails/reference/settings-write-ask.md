# Settings-write ask

The `settings-write-ask` checkpoint returns `permissionDecision: "deny"` when a **file-editing
tool call** (`Write`, `Edit`, `NotebookEdit`) targets a Claude Code settings file, in every
session and permission mode, so no settings edit waits on a prompt nobody may answer. The reason
tells the agent to show the owner the file and the exact change to make themselves. It matches
only the settings files Claude Code reads: `settings.json` in the user settings directory
(`CLAUDE_CONFIG_DIR`, else `~/.claude`), `settings.json` and `settings.local.json` in `.claude/`
under the project directory or the session's working directory, `settings.local.json` at the main
checkout's root, plus `managed-settings.json` and `managed-settings.d/` drop-ins in the managed
system directory. A fixture or example named `.claude/settings.json` elsewhere is not matched.
Kill switch: the `settings_write_ask_enabled` plugin option.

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

**What it does not see.** The checkpoint matches tool names and file paths, not the file on
disk. These routes change a settings file without a deny:

- A write through the shell: a redirect, a heredoc, `sed -i`, `cp`, `tee`, or a script run by
  `Bash` or `PowerShell`. None of them passes through a file-editing tool.
- A tool that renders configuration into place from a source elsewhere, such as a dotfile manager
  applying a template or symlink. That write is a legitimate action by another program, inside the
  session or outside it.

Claude Code's `ConfigChange` hook event fires on a settings change whatever wrote the file, but it
reacts after the write rather than asking before it. That is a different control from this one,
and this plugin does not register it.

- **Pointer:** [hooks § ConfigChange](https://code.claude.com/docs/en/hooks#configchange) and
  [§ ConfigChange decision control](https://code.claude.com/docs/en/hooks#configchange-decision-control);
  for what a PreToolUse matcher filters on,
  [hooks § Matcher patterns](https://code.claude.com/docs/en/hooks#matcher-patterns).

**Decision (#3864): the claim is narrowed, and the hook is not widened.** Adding the shell lane
would put an always-on `Bash|PowerShell` hook under the
[hook-budget](../../../docs/contracts/hook-budget/README.md) ceiling on every shell call in every
consumer. It would recognize a settings write only by guessing from the command string, and it
would still miss the render-into-place route. So even after paying that cost, the checkpoint could
not honestly claim every settings write. `/context-budget:audit fix` edits project settings
through a file-editing tool, so the checkpoint covers that write path.
Treat a future audit that finds this gap as re-filing it, not as a new defect.

The registration carries no `if` filter, so the hook process spawns on every matched write and the
script decides. An `if` gate was evaluated for this row and rejected. A probe on Claude Code 2.1.285
on Windows (2026-09-30) found that in a hook `if`, an `Edit(...)` rule does not match a Write tool
call at any path tested, inside or outside the working directory. `Write(...)` and `Edit(...)`
rules each match absolute paths outside cwd for their own tool, under every form tested: the
home-relative `~/`, the root-anchored `//`, the drive-letter spelling, the root-anchored recursive
glob, and an unanchored `*.json`. An earlier probe on 2.1.258 (2026-09-02) attributed the skipped
rules to the path; on 2.1.285 the path is not the cause, and 2.1.258 was not re-probed. Permission
rules differ: there, an `Edit` rule covers every built-in file-editing tool. One `Edit(...)` gate on
this `Write|Edit|NotebookEdit` row would therefore drop every Write silently, which is the opposite
of what the checkpoint exists to do. The row stays unconditioned; splitting it into a gated row per
tool needs its own probe, and NotebookEdit was not probed.

- **Pointer:** [hooks § Common fields](https://code.claude.com/docs/en/hooks#common-fields) (`if`
  uses permission rule syntax) and
  [permissions § What `Read` and `Edit` rules cover](https://code.claude.com/docs/en/permissions#what-read-and-edit-rules-cover).
- **As of:** 2026-10-29.
- **Recheck trigger:** a Claude Code release note saying a hook `if` `Edit(...)` rule matches Write
  tool calls. Re-probe before gating this row.
