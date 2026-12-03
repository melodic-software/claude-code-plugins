# markdown-format

A Claude Code plugin that formats and lints Markdown with
[`markdownlint-cli2`](https://github.com/DavidAnson/markdownlint-cli2). In a session it formats the `.md` and `.mdc` files a batch of tool calls wrote with
`markdownlint-cli2 --fix`, once per batch, and says nothing. At `git commit` one `format` entry
rewrites the staged Markdown, re-stages it, and blocks the commit only on a finding `--fix` left
on a line the commit adds. The entry covers every author, people and other agents included, so
findings reach whoever commits and no finding reaches Claude per edit.

It uses **your repository's own markdownlint configuration**. It ships none and imposes
no rules of its own. A repository with no discoverable markdownlint config has chosen no
Markdown style, so nothing runs there. Carrying a config **is** the opt-in.

A repository whose `docs/conventions/source-control.yaml` names a `standards_repository`
(`<owner>/<repo>`) uses that repository's `.markdownlint-cli2.jsonc`, read from a local checkout: `STANDARDS_DIR`
when set, else `<ghq root>/github.com/<owner>/<repo>` (`git config ghq.root`, default `~/ghq`).
It is the `--config` base, an opt-in too, and the repository's own configs merge over it
rule by rule, so they extend or partly override it. A standards config that could run code
(`customRules`, `markdownItPlugins`, `outputFormatters`) is never used. With no such checkout or file, only the repository's own config counts.

The hooks run only this plugin's markdownlint-cli2 adapter (`git-hooks/adapters.sh`). They
never run a command from the repository's markdown record (`docs/conventions/ecosystems/markdown.yaml`):
`/toolchain:lint` and `/toolchain:check` run that on request, and `/markdown-format:setup check`
says when one exists.

## Behavior

- **One rewrite per batch.** `hooks.json` registers one `PostToolBatch` row. The event has
  no matcher, so the launcher flag `--skip-unless-batch-writes` ends the row before
  bash starts unless the batch writes a `.md` or `.mdc` file. The script then reads the `Write`,
  `Edit` and `MultiEdit` calls in the batch, rewrites the `.md` and `.mdc` files they
  named, once per repository root, and prints nothing. A file that only a `Read` named is
  never rewritten.
- **Config opt-in.** A file is touched only when a markdownlint config that
  `markdownlint-cli2` discovers on its own exists between the file's directory and the
  repository root. A config the tool reads only when a flag points it there does not open
  the gate. Which file names it discovers, and how a nested config scopes, is
  [markdownlint-cli2: Configuration](https://github.com/DavidAnson/markdownlint-cli2#configuration)'s
  to say. The batch row and the pre-commit entry read the same gates
  (`git-hooks/markdown-gates.sh`) through the adapter.
- **A config that can run code waits for your approval.** The plugin treats a `.cjs` or
  `.mjs` config, and a config naming `customRules`, `markdownItPlugins` or
  `outputFormatters`, as able to run code the repository supplies. How markdownlint-cli2
  loads those is
  [markdownlint-cli2: .markdownlint-cli2.cjs or .markdownlint-cli2.mjs](https://github.com/DavidAnson/markdownlint-cli2#markdownlint-cli2cjs-or-markdownlint-cli2mjs)'s
  and, for the three keys,
  [markdownlint-cli2: .markdownlint-cli2.jsonc](https://github.com/DavidAnson/markdownlint-cli2#markdownlint-cli2jsonc)'s
  to say (as of 2026-11-03; recheck when either section changes which config formats or keys
  load modules). Until you approve that config state,
  the files it governs are neither rewritten nor checked: the `format` entry prints a
  trust-gate line at commit, and the batch row stays silent. See [Trust model](#trust-model).
- **Gitignored paths are out of scope for the batch row.** A file git excludes, a scratch
  tier such as `.work/**`, build output, or a vendored tree, is not rewritten. The verdict
  comes from `git check-ignore`; which ignore sources it reads is
  [git-check-ignore: description](https://git-scm.com/docs/git-check-ignore#_description)'s
  to say. A **tracked** file is never treated as ignored. Set
  `markdown_format_lint_gitignored` to `true` to bypass this check. What markdownlint-cli2's
  own `ignores` and `gitignore` keys do then is
  [markdownlint-cli2: .markdownlint-cli2.jsonc](https://github.com/DavidAnson/markdownlint-cli2#markdownlint-cli2jsonc)'s
  to say. The pre-commit
  entry only sees files git stages, so it needs no such rule.
- **Write paths the batch row does not see.** It reads only `Write`, `Edit` and `MultiEdit`
  calls. A file written through `Bash`, `PowerShell` or an MCP tool is not rewritten in
  the session; the `format` entry formats it at commit.
- **Files under `.githooks/` are never rewritten.** They are installed copies of check
  scripts.
- **The batch row needs a git working tree.** The file must sit inside one (or inside
  `CLAUDE_PROJECT_DIR`); a scratch file outside any repository is left alone.
- **Silence does not mean it ran.** The batch row prints nothing, and so do the policy
  skips: no markdownlint config, an unapproved code-capable config, a gitignored path. To tell the
  cases apart, check the file or run `/markdown-format:setup check`.
- **No per-edit findings.** Claude learns of a rewrite at its next edit of the file, which
  reports that the file changed on disk. Findings `--fix` cannot resolve are reported at
  commit by the `format` entry, as `<path>:<line>: <message>` on stderr with exit 1, only for
  lines the commit adds.
- **File names are literal paths.** Each file reaches `markdownlint-cli2` with the `:` prefix
  its `--help` gives for a literal path, as an argument and never as shell text, so a name
  holding `[` or starting with `#` or `-` is checked as itself.

## Trust model

Neither the batch row nor a pre-commit entry runs `markdownlint-cli2` under a
code-capable config without an explicit approval of that exact content state. A person's
commit gets a trust-gate line naming the config and the approval marker to create; an
agent commit's line says the run was skipped and that approval is yours, without the
command that grants it. To approve, review the config and every module it references,
with the trust you give your build and CI configuration, then create the marker directory
with the exact `mkdir -p` command your notice carries. The marker lives under the
repository's git common directory, in `markdown-format/trust-approvals`, so one approval
covers the batch row, the pre-commit entry, the end-of-turn row, an agent's commit and your own.

The marker is content-addressed over the repository, every governing code-capable config,
and every repository file those configs reference by a string literal or path-shaped
token (transitively, bounded at 64 files), so a change to any of them, including a branch
switch that swaps module bytes under an unchanged config, revokes the approval. The scan
stops at the 64th file as soon as more are queued. From a `package.json` reached by resolving a
package directory it follows only the `main` value, the one file loading the directory runs. A
`package.json` a file names directly, or one with an `exports` map, a loader key, a `\u` escape
or an escaped `main`, is read whole. A file named in a JSON or YAML
file that names no `customRules`, `markdownItPlugins` or `outputFormatters` key is pinned, but
unless it is a JSON, YAML, TOML, JavaScript or extensionless file the scan does not read it for
further references and it does not count toward the bound; a file such a key could name is
read, and checked as JavaScript when it is JavaScript or, whatever its extension, contains a
`require(`, `import`, `eval(` or `exports` form. Detection
is a text scan, so some states get no approval route and stay skipped: a config with a
backslash inside a quoted string or, in YAML, an escaped line join or a `!!` tag (it can
spell a key the scan cannot see); a JavaScript config or module that builds a path (the
`path` module, string concatenation, a template, `__dirname`, `process`) or calls a loader
with an argument the scan cannot read; a `.cjs` or `.mjs` cli2 config that names
`customRules`, `markdownItPlugins` or `outputFormatters`; a symlinked module, or one that
resolves outside the repository. Use a declarative JSONC or YAML config, with custom rules
named there, to stay covered.

## Git pre-commit entry

One entry, resolved per file to the adapter where a markdownlint config governs it.
**`format`** (`git-hooks/format.sh`) refuses a partly staged Markdown file untouched, with
`<path>: partly staged; format it or stage it fully, then commit`, then runs
`markdownlint-cli2 --fix` once over a copy of the staged `.md` and `.mdc` files, applies only the
diff hunks whose lines overlap the staged changes, and re-stages the files it rewrote. Untouched
lines stay byte-identical; when `--fix` would have rewritten untouched lines, it notes the skipped
drift on stderr. The findings that same run leaves unfixed are moved to their lines in the file as
committed, and one on a line the commit adds blocks the commit. A run that exits non-zero with no
`<path>:<line>` finding fails the commit with the tool's output. A staged file since deleted from
the work tree is checked from the index by the `lint` script (`git-hooks/markdown-lint.sh`),
which also serves the end-of-turn row and a manual run: it runs `markdownlint-cli2` without `--fix` beside links to the
repository's markdownlint configs, so a config whose `fix` property is true cannot make it rewrite
your files. One `markdownlint-cli2` run per commit keeps the entry inside a git hook's 3 s budget;
a separate `lint` entry cost a second run. Most repositories using this plugin have no markdownlint
CI lane, so the check stays at commit.

The entry refuses a commit whose markdownlint config above a staged file differs between the
index and the work tree. `/markdown-format:setup apply install-git-hooks [scope=local|shared]`
registers it with lefthook, husky or plain git hooks, and `/markdown-format:setup check` reports
drift. An install of the earlier single `markdown-check` entry is reported as superseded and
retired by `apply install-git-hooks`; a decline of it carries to the `format` entry. An install of
the separate `lint` entry of earlier releases is reported and retired the same way. `git config
checks.markdown-format.lint.declined true` keeps the lint check off: the entry still formats and
reports no finding. A missing `markdownlint-cli2` follows the check-placement contract: an agent
commit fails with the install command, a person gets a notice, and `git -c
checks.skipmissing=markdownlint-cli2 commit` skips it once.

A `Stop` row runs the `lint` script with `--worktree`: when a turn ends it checks the
uncommitted changes and rewrites nothing. The `markdown_format_end_of_turn` option picks what
happens to the findings:

- **Unset (the default):** a warning shows you the findings, and the turn ends. Claude does
  not see them. The row exits 0 with a `systemMessage`.
- **`true`:** the findings go back to Claude, which keeps working to fix them, at most once
  per turn. The row exits 2.
- **`false`:** the row runs no check.

Missing-tool lines stay out of that report, since the `SessionStart` probe reports the tool;
a finding printed beside one still comes through.

## Requirements

- [Node.js](https://nodejs.org/) on `PATH`. Every hook row starts through
  `hooks/exec-bash.mjs`, so without `node` the hooks do not launch and nothing is
  enforced. `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"` reports it.
- Bash 3.2 or later. On native Windows, install
  [Git for Windows](https://code.claude.com/docs/en/setup#set-up-on-windows) so
  Claude Code can run this Bash hook; WSL is also supported.
- [`jq`](https://jqlang.org/) to read the tool calls in a batch. Without it the batch row
  does nothing.
- [`git`](https://git-scm.com/) for the batch row's scope checks and for the pre-commit
  entry.
- [`markdownlint-cli2`](https://github.com/DavidAnson/markdownlint-cli2), installed
  explicitly either on `PATH` or as a pinned dependency in the consuming repository. For
  the latter, the plugin uses the extensionless `node_modules/.bin/markdownlint-cli2`
  shim that npm supplies for POSIX shells and Git Bash, found by walking up from the file
  to the repository root. It resolves symlinks first and rejects a shim whose physical
  target escapes the repository's `node_modules` tree. The plugin never falls back to
  `npx`, installs a package, or touches the network.

With harness-ops enabled, a missing `markdownlint-cli2` or `jq` is reported once per session by
this plugin's `lib/prerequisites.mjs probe`, which harness-ops' `SessionStart` runner starts and
which also reports a missing, stale or edited git-hook entry. The runner skips it while
`markdown_format_enabled` is false. The probe reports `markdownlint-cli2` only where a
markdownlint config sits in the project directory or above it or is tracked anywhere in its
repository (`when` in `prerequisites.json`), so a repository that never opted in hears nothing
about it.

### Hook budget accounting

Per [`docs/contracts/hook-budget/README.md`](../../docs/contracts/hook-budget/README.md),
the `PostToolBatch` row is always-on: the event has no matcher, so it fires on every batch
of every session. Its launcher flag `--skip-unless-batch-writes` closes before bash starts
unless a `Write`, `Edit` or `MultiEdit` call in the batch names a `.md` or `.mdc` file, so a
batch that only reads Markdown costs the `node` launcher alone. Measured on WSL2 Ubuntu (bash
5.3.9, markdownlint-cli2 0.23.3, node 24) on 2026-10-15, before that flag, with the row
launched as `hooks.json` registers it, ten fires per case; spawns are from
`scripts/hook-census.sh`:

| Batch | Median wall | Min-max | Spawns |
| --- | --- | --- | --- |
| No `.md` in the payload | 0.057 s | 0.050-0.062 s | 1 (the `node` launcher) |
| A `Read` of a `.md` file, nothing to rewrite | 0.076 s | 0.060-0.096 s | 6 (1 with the flag, counted from the code) |
| One `Edit` of a `.md` file that needs a rewrite | 0.446 s | 0.389-0.623 s | 21 |

The ceiling for a per-batch formatter row is 1 s median per fire, so the row ships.
`.performance/ratchets.json` holds a batch that only reads a `.md` file at 1 spawn, and the `Stop` row with
`markdown_format_end_of_turn` set to `false` at 1 spawn. The remaining time of the
rewrite case is `markdownlint-cli2` itself, one Node process per root. With the format and lint
split, the census's rewrite path (one `Edit` of a `.md` file under a root config) measured 25
spawns against 24 before it, on 2026-11-17 on WSL2 Ubuntu: the added exec is the `sh -c` that
hands file names to the tool as arguments.

With the option unset, its default, the `Stop` row starts bash and the check script on every
turn end. On a clean tree that costs 20 spawns (11 creations, 9 execs) and 45.6 ms mean against
25.3 ms with the option `false` (WSL2 Ubuntu, `hyperfine -N`, 60 runs each), held at 20 spawns in
`.performance/ratchets.json`. On Windows (Git Bash 5.3.15, 40 runs each) the same path takes 447.5 ms
mean against 90.6 ms with the option `false`, about 357 ms per turn end: inside the 2,000 ms Stop
wall and the 1 s per-fire ceiling, and the spawn count is what any reduction would cut.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install markdown-format@melodic-software
```

Then verify the runtime prerequisites with `/markdown-format:setup check`;
`/markdown-format:setup apply` resolves anything the check reports with
guidance, and `/markdown-format:setup apply install-lint` additionally
authorizes installing `markdownlint-cli2` as a dev dependency through the
repository's own package manager.

## Configuration

The rules themselves are never configured here. The plugin's only rule source is
the markdownlint config already in your repository, which it reads automatically.
To change the rules, edit your repo's markdownlint config. To exempt a path that git
tracks, use the `ignores` (or `gitignore`) key in a `.markdownlint-cli2.*` config; the
plugin keeps no exemption list of its own. The
batch row and both pre-commit entries pass each file as a literal path. Whether a key applies
to a literal path is
[markdownlint-cli2: .markdownlint-cli2.jsonc](https://github.com/DavidAnson/markdownlint-cli2#markdownlint-cli2jsonc)'s
to say.

Three `userConfig` options tune the hooks:

| Option | Type | Default | Effect |
|--------|------|---------|--------|
| `markdown_format_enabled` | boolean | `true` | Kill switch for the hooks. Set `false` for a clean no-op. |
| `markdown_format_lint_gitignored` | boolean | `false` | Bypass the batch row's git-ignore check. Off by default: an excluded path is not rewritten. It does not override markdownlint-cli2's own `ignores` / `gitignore` config. |
| `markdown_format_end_of_turn` | boolean | unset | Run the `lint` script over the uncommitted changes when a turn ends. Nothing is rewritten. Unset, a warning shows you the findings and the turn ends; `true` hands them back to Claude once per turn; `false` runs no check. |

Set them interactively with `/plugin configure markdown-format@<marketplace>`, or headless on
the install command:

```shell
claude plugin install markdown-format@<marketplace> --config markdown_format_enabled=false
```

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `markdown_format_enabled` | boolean | `true` | After each batch of tool calls, run markdownlint-cli2 --fix over the Markdown files it wrote (runs only where a markdownlint config governs the file) |
| `markdown_format_lint_gitignored` | boolean | `false` | By default the hook leaves gitignored files alone: a scratch tier the repo excludes is not rewritten. Set true to bypass this hook's git check; markdownlint-cli2's own ignores and gitignore config still apply, so a path your markdownlint config excludes stays untouched. |
| `markdown_format_end_of_turn` | boolean | *(none)* | When a turn ends, run the lint script over the uncommitted changes; nothing is rewritten. Unset (the default) shows markdownlint findings to you in a warning and the turn ends. true hands them back to Claude, at most once per turn. false runs no check. |

### How to set these

Set the options above for `markdown-format@<marketplace>`, replacing `<marketplace>` with the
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
