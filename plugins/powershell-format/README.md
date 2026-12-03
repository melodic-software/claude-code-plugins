# powershell-format

A Claude Code plugin that formats PowerShell at git pre-commit and lints it at the end of a turn.
On every commit that stages a `.ps1`, `.psm1`, or `.psd1` file, its PSScriptAnalyzer adapter runs
[PSScriptAnalyzer](https://learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/overview)'s
`Invoke-Formatter` on the lines the commit adds, formatting in place and re-staging the result. It
covers every author, human or agent, once the entry is installed with
`/powershell-format:setup apply install-git-hooks`. `Invoke-ScriptAnalyzer` linting is left to CI
and the opt-in end-of-turn check: a whole-file analysis of a large script runs past the 3 s a git
hook job may take.

It uses **your repository's own analyzer settings**. It ships no rules of its own
and runs only when your repo has opted into a `PSScriptAnalyzerSettings.psd1`. The hooks run
only this adapter; they never run a command from the repository's powershell record
(`docs/conventions/ecosystems/powershell.yaml`), which `/toolchain:lint` and `/toolchain:check` run on
request.

## Behavior

- **Pre-commit entry `format`.** The lines a commit adds to its staged PowerShell files are
  rewritten with `Invoke-Formatter -Range` and re-staged; the rewritten paths print on stdout.
  Each range is formatted inside the top-level statements that hold it, so a one-line change to a
  3,000-line script costs about what the enclosing function costs, and lines the commit leaves
  alone keep their formatting. A file that does not parse is formatted whole, still limited to the
  added lines. A file that is partly staged is refused untouched (`<path>: partly staged; format it
  or stage it fully, then commit`), because re-staging a rewrite would stage its unstaged hunks
  too. It reports no finding. `Invoke-Formatter` applies only the formatting rules your settings
  file configures. The formatter sees only pwsh's own modules (`$PSHOME/Modules`): PSScriptAnalyzer
  looks up every command name, and a name it cannot resolve otherwise searches every installed
  module, about 60 to 115 ms each. So a command from another installed module is not case-corrected
  or alias-expanded at commit; CI linting still reports it. It replaces the `powershell-check` entry
  of earlier releases; a decline of that
  entry carries to it.
- **No pre-commit lint.** The `lint` script still exists for the end-of-turn check and a manual
  run (`git-hooks/lint.sh`, or `--worktree` for the uncommitted changes): `Invoke-ScriptAnalyzer`
  reports, never rewrites, and findings print as `<path>:<line>: [<severity>] <rule>: <message>`,
  blocking only on a line the change adds. Run it in CI for every pull request.
- **No per-edit hook.** Nothing runs when Claude edits a PowerShell file. A rewrite costs
  more than the 1 s per-batch ceiling (see [Hook budget](#hook-budget-accounting)), and a
  finding reported per edit costs the model attention without helping it finish. Formatting
  happens at commit, and findings arrive in CI or from the end-of-turn check.
- **Opt-in end-of-turn check.** With `powershell_format_end_of_turn` on, a Stop row runs the
  `lint` script over the uncommitted changes. The row runs with `asyncRewake`, so the turn ends
  without waiting; findings wake Claude, once per set of findings in a session. In a `claude -p`
  or Agent SDK run the session can end first, so CI stays the gate there. Off by default.
- **Opt-in on a settings file.** PSScriptAnalyzer runs **only on a file a
  `PSScriptAnalyzerSettings.psd1` governs**, found by walking up from the file to the
  repository root and stopping at the closest one, and the entries pass that file to the
  analyzer explicitly. A repo without a settings file is left untouched rather than
  formatted and linted with PSScriptAnalyzer's built-in defaults. A settings file that
  declares `CustomRulePath` is additionally gated on explicit approval. See
  [Trust model](#trust-model).
  **Pointer**: when deciding how PSScriptAnalyzer finds settings on its own, fetch
  [Settings Support in ScriptAnalyzer](https://learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/using-scriptanalyzer#settings-support-in-scriptanalyzer)
  live.
- **Installed copies are skipped.** A file under `.githooks/` is never rewritten.
- **File names are data.** They reach `pwsh` as arguments, never as shell text.
- **Missing tools.** A missing `pwsh` or PSScriptAnalyzer module fails an agent's commit with
  the install command and a one-line skip key (`git -c checks.skipmissing=pwsh commit ...`,
  or `PSScriptAnalyzer`); a person's commit gets a one-line notice and proceeds. `pwsh` is
  resolved from `PATH` and is never downloaded.

## Trust model

The opt-in `PSScriptAnalyzerSettings.psd1` is **executed-adjacent configuration**,
not inert data. A settings file may declare a `CustomRulePath` naming PowerShell rule
modules, and this plugin treats every module it names as code the analyzer may run.
The entries therefore never run the
analyzer under such a settings file without an explicit approval: it skips the
run and prints a trust-gate notice. A person's notice names the settings file and the approval marker to
create; an agent commit's notice says the run was skipped and that approval is
yours, without the command that grants it. To approve, review the settings file and every rule module it
references. Treat them with the same trust you give your build and CI
configuration, then create the marker directory using the exact `mkdir -p`
command your notice carries. The marker lives under the repository's git common
directory, in `powershell-format/trust-approvals`, so one approval covers the end-of-turn
row, an agent's commit and your own. The marker is content-addressed over the
repository, the settings file, every file reachable under each declared
`CustomRulePath` entry (recursively for directories), and every repository
file those files reference by string literal (transitively, bounded), so a
change to the settings, to any referenced rule module, or to a file a rule
module loads, including a branch switch that swaps module bytes under an
unchanged settings file, revokes the approval and re-gates the run.
Detection uses PowerShell's restricted data-file parser, not a textual
scan. A settings file that parser cannot read is treated as code-loading
and stays gated. A `CustomRulePath` entry that does not resolve to
hashable content leaves the state unverifiable with no approval route.
When no approval store can be found the gate fails closed and the
run stays skipped. A settings file without
`CustomRulePath` is declarative rule configuration and runs immediately.

- **Pointer**: when deciding what a declared `CustomRulePath` loads, fetch
  [Using PSScriptAnalyzer: Custom rules](https://learn.microsoft.com/powershell/utility-modules/psscriptanalyzer/using-scriptanalyzer#custom-rules)
  live.

## Requirements

- **Bash.** The check scripts run under Bash 3.2+. On native Windows, install
  [Git for Windows](https://code.claude.com/docs/en/setup#set-up-on-windows) so
  Claude Code and git hooks can run them under Git Bash.
- **Node.js** on `PATH`. Every handler in `hooks/hooks.json` runs through
  `node hooks/exec-bash.mjs`, which starts the Bash script, and `/powershell-format:setup`
  runs the git-hook installer with it. We do not assume a Claude Code
  install brings Node, so without `node` the hooks do not launch and say nothing.
  Pointer: when deciding whether an install brings Node, fetch
  [setup: Install with npm](https://code.claude.com/docs/en/setup#install-with-npm) and
  [System requirements](https://code.claude.com/docs/en/setup#system-requirements) live.
  [Install Node.js](https://nodejs.org/en/download).
- **PowerShell 7+** (`pwsh`) on `PATH`
  ([install](https://learn.microsoft.com/powershell/scripting/install/installing-powershell)). The
  plugin probes `pwsh` only; legacy Windows PowerShell 5.1 (`powershell.exe`) is not used. If absent,
  a SessionStart probe reports the missing `pwsh` once per session,
  from `prerequisites.json`, naming the bundled checker. The probe reports it only where a
  `PSScriptAnalyzerSettings.psd1` sits in the project directory or above it or is tracked anywhere
  in its repository, and only while `powershell_format_enabled` is not false. `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`
  is read-only and installs nothing.
- The **PSScriptAnalyzer** module installed
  (`Install-Module PSScriptAnalyzer`). Neither the probe nor the checker sees a module;
  `/powershell-format:setup check` reports it.
- A **`PSScriptAnalyzerSettings.psd1`** in your repo. That file is the opt-in.

### Hook budget accounting

Per [`docs/contracts/hook-budget/README.md`](../../docs/contracts/hook-budget/README.md),
the plugin's always-on hook is the Stop row. With `powershell_format_end_of_turn` at its
default (false) the `--require-true` gate closes inside the `node` launcher, so a turn end
costs one process (`.performance/ratchets.json` holds that at 1 spawn). The row runs in the
background (`asyncRewake`), so that process adds nothing to the turn-end wait.

There is no `PostToolBatch` row. A row that rewrites the PowerShell a batch wrote has to start
`pwsh` and load PSScriptAnalyzer, and the measured cost is over the 1 s per-batch ceiling.
Measured on WSL2 Ubuntu (Linux 6.18) with bash 5.3.9, pwsh 7.6.6, PSScriptAnalyzer 1.25.0 and
`node` 24, ten fires each of the row as a prototype launched through `exec-bash.mjs`:

| Batch | Median wall | Min-max |
| --- | --- | --- |
| No `.ps1` in the payload | 0.039 s | 0.035-0.041 s |
| A `Read` of a `.ps1` file, nothing to rewrite | 0.052 s | 0.048-0.058 s |
| One `Edit` of a `.ps1` file that needs a rewrite | 1.03-1.13 s (three runs) | 0.82-1.38 s |

The pre-commit entry over the same single file, rewrite included, measured 0.80 s median
(0.71-0.90 s) with `pwsh` as the only slow part; this host is not the Windows reference host
the convention names, so re-measure there.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install powershell-format@melodic-software
```

Then verify prerequisites with `/powershell-format:setup check`.

## Configuration

The formatting and linting rules come from the
`PSScriptAnalyzerSettings.psd1` already in your repository, which the entries read
automatically. To change the rules, edit that file.

Two behavior knobs are exposed as native `userConfig` options:

| Option | Default | Effect |
|--------|---------|--------|
| `powershell_format_enabled` | `true` | Toggle for the end-of-turn check and the session-start probe; set `false` for a clean no-op. |
| `powershell_format_end_of_turn` | `false` | Check the uncommitted changes in the background after a turn ends; findings wake Claude. |

Set it interactively with `/plugin configure powershell-format@<marketplace>`, or headless
on the install command:

```shell
claude plugin install powershell-format@<marketplace> --config powershell_format_enabled=false
```

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `powershell_format_enabled` | boolean | `true` | Turns the end-of-turn check and the session-start probe on or off. The git pre-commit entries are registered by /powershell-format:setup apply install-git-hooks and are not affected. |
| `powershell_format_end_of_turn` | boolean | `false` | After each turn ends, run the lint script in the background over the lines changed since the last commit; findings wake Claude, once per set of findings in a session. Nothing is rewritten. Off by default. |

### How to set these

Set the options above for `powershell-format@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## License

MIT (SPDX-License-Identifier: MIT).
