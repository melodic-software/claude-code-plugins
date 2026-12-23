---
description: "Verify go-format prerequisites and Go hooks (check [inspect]), or resolve and register its git pre-commit entry (apply [install-git-hooks])."
argument-hint: "[check|apply] [inspect|install-git-hooks [scope=local|shared]]"
user-invocable: true
disable-model-invocation: true
allowed-tools:
  - "Bash(command -v jq*)"
  - "Bash(command -v node*)"
  - "Bash(command -v goimports*)"
  - "Bash(node \"${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs\" verify:*)"
  - "Bash(node ${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs verify:*)"
  - "Bash(node \"${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs\" inspect:*)"
  - "Bash(node ${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs inspect:*)"
  - "Bash(node \"${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs\" plan:*)"
  - "Bash(node ${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs plan:*)"
  - "Bash(sh \"${CLAUDE_PLUGIN_ROOT}/git-hooks/format.sh\" --resolve)"
  - "Bash(sh \"${CLAUDE_PLUGIN_ROOT}/git-hooks/format.sh\" --resolve:*)"
  - "Bash(sh ${CLAUDE_PLUGIN_ROOT}/git-hooks/format.sh --resolve)"
  - "Bash(sh ${CLAUDE_PLUGIN_ROOT}/git-hooks/format.sh --resolve:*)"
shell: bash
---

# Setup

## Pre-computed context

`check`'s tool probes ran at load time. Read these rows instead of re-issuing them; each shows the
tool's path when present, or `absent` when missing:

- `jq`: !`command -v jq 2>/dev/null || echo absent`
- `node`: !`command -v node 2>/dev/null || echo absent`
- `goimports`: !`command -v goimports 2>/dev/null || echo absent`

A row reading `[shell command execution disabled by policy]` carries no result: run that tool's
`command -v` probe via Bash instead.

- **Pointer**: for the placeholder a skipped load-time command leaves, fetch
  [skills § Inject dynamic context](https://code.claude.com/docs/en/skills#inject-dynamic-context)
  live.
- **As of**: 2026-11-11
- **Recheck trigger**: the placeholder text changes.

## Purpose

Thin check-centric setup per the uniform setup contract (`docs/plugin-philosophy.md`
"Setup is explicit and repeatable" in the marketplace repository): `check` inspects and
reports, `apply` resolves. Go formatting and linting are two concerns. The hooks run only the
plugin's shipped format adapter (goimports, formatting and import ordering only) and never run a
command from the repository's go record (`docs/conventions/ecosystems/go.yaml`), which `/toolchain:lint` (if enabled)
and `/toolchain:check` (if enabled) run on request. The plugin ships no lint adapter, so the hooks run nothing
for Go linting. The only consumer-project files this plugin owns are its git-hook entry copies,
which `apply install-git-hooks` writes; the record is written by `/toolchain:setup apply go` (if enabled),
never here. Unlike its sibling formatter plugins, whose adapters run only where their tool's own
config opts a file in, the format adapter has no consumer-config opt-in gate, so the tunables
are the native `userConfig` options: `go_format_enabled` and `go_format_lint_gitignored`. The adapter resolves `goimports` on `PATH` only, never a project
dependency, so `apply` is guidance-only for tools: it never installs anything, matching the
plugin philosophy's never-download-silently rule.

Action routing: no argument or `check` runs the check; `check inspect` runs only the
`check inspect` section; `apply` runs the check first, then
prints remediation guidance for each FAIL. Both are non-interactive. When the action is
given, run it without asking. `apply install-git-hooks` asks only where its section says to.

## `check` (read-only)

The hook script (`${CLAUDE_PLUGIN_ROOT}/hooks/go-format.sh`), the entry and the resolver they
share are the single source of truth for what the plugin requires and how it resolves things;
step 5 asks the resolver itself.

**Read it first.** Open `${CLAUDE_PLUGIN_ROOT}/hooks/go-format.sh` with the Read tool before
any probe. Probe what it actually does, don't recite this file. Then read the
pre-computed tool rows, run the remaining probes via Bash, and report a PASS/FAIL/INFO
table with one remediation line per FAIL. Do not modify anything.
Read each option value from this text; never put a `${user_config.*}` string in a shell command.
Open plugin files by the `${CLAUDE_PLUGIN_ROOT}` paths this skill names; never Glob or Grep the plugin directory.
An installed plugin runs from a deeply nested cache path, and a search passed that path can fail
to start on some hosts because the path is too long, while reading a named file still works.

When the plugin's toggle is disabled, every prerequisite absence except `node` downgrades from
FAIL to INFO. The hook exits through its enabled-gate before probing anything, so a deliberately
disabled plugin is not broken. Report those probes informationally and note that re-enabling
restores the FAIL semantics. A missing `node` stays FAIL in either state: Claude Code launches
`node` before the launcher can read the toggle, so both hook rows fail to start. A tool the git
pre-commit entry needs keeps the grade it gets with the toggle on while that entry is installed
(step 9 reports it as a `tool` line beside an `ok`, `stale` or `modified` entry): the entry runs at
commit outside Claude Code and reads no toggle.

1. **Bash version.** Check against the hooks' floor, Bash 3.2 or newer (`${CLAUDE_PLUGIN_ROOT}/hooks/hook-file-path.sh`).
2. **`jq`.** The pre-computed `jq` row. FAIL if absent: the edit hook then does nothing,
   since it reads the file paths with `jq`.
3. **`node`.** The pre-computed `node` row. FAIL if absent: every hook row launches through
   `node hooks/exec-bash.mjs`, so without node the hooks do not start and nothing is enforced.
   The row reflects Bash's PATH, while Claude Code resolves the hook's `node` from its own
   environment (`docs/formatter-path-probes.md`), so a PASS here does not establish that hooks
   launch. If hooks fail to start despite a PASS, report hook availability as unestablished.
4. **`goimports` binary.** The pre-computed `goimports` row (the hook resolves PATH only, no
   `.venv`-style per-repo convention). Report the resolved path and `goimports -h`'s first line
   when found (goimports has no `--version` flag; the help header is the closest signal). FAIL
   when absent. The hook then skips the files, and the `SessionStart` probe reports the absence
   in every repository where the plugin is enabled, with or without `.go` files.
5. **What each concern resolves to.** From the repository root run
   `sh "${CLAUDE_PLUGIN_ROOT}/git-hooks/format.sh" --resolve`. It prints a format row and a lint row:
   plugin, concern, source, tool, found, detail, tab-separated, and runs nothing. Append repository
   paths (`--resolve cmd/a.go internal/b.go`) for one format row per file; a generated file
   resolves to nothing. The adapter's rules are in `${CLAUDE_PLUGIN_ROOT}/git-hooks/adapters.sh`: read them
   to explain a row. Report from the rows, never from this text:
   - format, `adapter:goimports` with found `yes`: PASS, ungated by design. Found `no` is the
     step 4 FAIL.
   - lint, `none` with detail `no shipped lint adapter`: INFO, the hooks run nothing for Go linting. When the person names a
     linter, find the repository's own linter by the steps in
     [reference/ecosystem-resolution.md](../../reference/ecosystem-resolution.md) and draft a
     `lint-cmd` holding `<files>` that only reports, with findings as `<path>:<line>` lines. Hand
     the draft to `/toolchain:setup apply go` (if enabled), the one writer of that key, so `/toolchain:lint` (if enabled) and
     `/toolchain:check` (if enabled) can run it on request.
   A detail saying a go record exists is INFO beside the row: the hooks never run it, and
   `/toolchain:lint` (if enabled) or `/toolchain:check` (if enabled) runs it on request.
6. **Hook toggle.** Report the effective `go_format_enabled` value:
   `${user_config.go_format_enabled}` (unexpanded or empty means default `true`).
   Report `git_hooks_auto_refresh` too: `${user_config.git_hooks_auto_refresh}` (unexpanded or empty
   means default `false`). The session-start probe belongs to the `plugin-diagnostics` plugin: without
   that plugin enabled there is no session-start notice, for a missing tool or a stale git-hook copy.
7. **Gitignored files.** Report the effective `go_format_lint_gitignored` value:
   `${user_config.go_format_lint_gitignored}` (unexpanded or empty means default `false`). At
   `false` the hook skips files the repository gitignores; a tracked file matching an ignore
   pattern stays in scope.
8. **Hook registration.** INFO: confirm the plugin is enabled for this project
   (`/plugin` → Installed) rather than parsing settings files.
9. **Git pre-commit entry.** Run `node "${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs" verify`
    from the repository. It lists `format`. Each line is `<state>\t<entry>[\t<detail>]`: `ok` is PASS, `declined` is
    INFO (this clone said no; silent at session start), and `missing`, `stale`, `modified` or `superseded` is a
    FAIL whose remediation is `apply install-git-hooks`; a `superseded` detail lists what an install under an earlier plugin or entry name left (the `goimports-format` entry `format` replaced), which that action removes on the user's yes. A `tool\t<tool>\tmissing` line means the
    installed entry cannot run here: list every such tool with its install method from the
    `${CLAUDE_PLUGIN_ROOT}/prerequisites.json` (Read that path), so a lane or cloud setup script can provision it before an
    auto-mode session commits. Outside a git repository, report INFO and skip the step.

There is no consumer-config probe. The format adapter has no consumer-config gate by design;
report that plainly as INFO, not as a gap.

## `check inspect` (read-only)

Follow [reference/git-hook-decisions.md](reference/git-hook-decisions.md) "check inspect", with `<plugin>` = `go-format` and
`<install>` = `${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs`.

## `apply install-git-hooks [scope=local|shared]`

Follow [reference/git-hook-decisions.md](reference/git-hook-decisions.md) "apply install-git-hooks", with `<plugin>` =
`go-format`, `<install>` = `${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs`, `<verify-step>` = `check` step
9, and the entry `format`.

The `format` entry rewrites: at commit it formats the staged Go files and stages the result, so
tell the user that a commit can change the files it contains, and that a partly staged Go file is
refused untouched. It fails a commit only for a file goimports cannot parse. There is no `lint`
entry. A decline of the earlier `goimports-format` entry carries to `format`.

## `apply` (idempotent)

Run `check`, then for each FAIL print remediation guidance. Never install anything. There is
no `apply install-goimports` write path. This skill follows the refusal template in
[docs/plugin-philosophy.md](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/plugin-philosophy.md#install-subactions-and-refusal) `### Install subactions and refusal`
and prints the consumer-run command instead. Reason 1 applies: the adapter resolves `goimports`
on `PATH` only, so the install it can use is a machine-level one, and a `go.mod` tool line is not
one the adapter finds.

After the consumer installs `goimports` themselves, re-run `check` with live Bash probes (the
pre-computed rows predate the install) and report its actual result. Report it resolved only after
the probe passes again. For everything else `apply` only points:

- missing `goimports`: the install hint in `${CLAUDE_PLUGIN_ROOT}/prerequisites.json` (Read that
  path), for the consumer to run; it needs a Go toolchain.
- missing `node` / `jq` / Bash: platform install instructions from the README Requirements section;
  this skill never installs system packages.
- toggle off: set `go_format_enabled` to `false` (and `go_format_lint_gitignored` the same way)
  through Claude Code's native flow, interactively with `/plugin configure go-format@<marketplace>`
  or by a headless route, as the marketplace's plugin-reconfiguration convention gives them in
  [§ The routes](../../reference/plugin-reconfiguration.md#the-routes)
  (it owns the verified-version record). Apply the scope and failure-signal caveats in its
  [§ Caveats every setup skill's short form carries](../../reference/plugin-reconfiguration.md#caveats-every-setup-skills-short-form-carries).
  Read both sections and print what they give, the fallback route, its behavior on an
  already-installed plugin and the scope to pass included, rather than only naming them, and
  leave out the verified-version record.
  Never uninstall to reconfigure; that section links what an uninstall deletes. This skill never
  writes user settings or `pluginConfigs`. Afterwards rerun `check` in a **fresh session**, since a
  same-session `check` can still show the old value, and report the observed effective value,
  never an unobserved change.

  - **Pointer**: for the headless command's flags, how it reports a saved or refused value, and
    when a saved value applies, fetch
    [plugin CLI reference § plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
    live.
- Go linting: `check` step 5's draft, for `/toolchain:setup apply go` (if enabled). The plugin ships no lint
  adapter and adds no linter of its own.

Re-running `apply` after everything passes changes nothing and reports "already configured".

## Next

- Repository lints Go (drafted `lint-cmd` ready): /toolchain:setup apply go.
- A hook stage over its time budget in `setup check inspect`: /performance:target.

## What this skill does not do

- Run the formatter or a linter. Editing any `.go` file exercises the hook end-to-end; `git commit`
  exercises the installed pre-commit entry.
- Write the go record: `/toolchain:setup apply go` (if enabled) does.
- Write the plugin cache, Claude Code user settings, or `pluginConfigs`.
- Install `goimports`. Installation is always the consumer's own choice and command, at the
  machine level, never a project dependency this skill records.
- Download tools, or run any during `check` or `apply` beyond the read-only `goimports -h` probe
  and the `install.mjs` commands named above.
