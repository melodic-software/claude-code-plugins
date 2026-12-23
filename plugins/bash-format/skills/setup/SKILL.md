---
description: "Verify bash-format prerequisites and shell hooks (check [inspect]), or resolve and register git pre-commit entries (apply [install-git-hooks])."
argument-hint: "[check|apply] [inspect|install-git-hooks [scope=local|shared]]"
user-invocable: true
disable-model-invocation: true
allowed-tools:
  - "Bash(command -v jq*)"
  - "Bash(command -v node*)"
  - "Bash(command -v shellcheck*)"
  - "Bash(command -v shfmt*)"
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
  - "Bash(sh \"${CLAUDE_PLUGIN_ROOT}/git-hooks/lint.sh\" --resolve)"
  - "Bash(sh \"${CLAUDE_PLUGIN_ROOT}/git-hooks/lint.sh\" --resolve:*)"
  - "Bash(sh ${CLAUDE_PLUGIN_ROOT}/git-hooks/lint.sh --resolve)"
  - "Bash(sh ${CLAUDE_PLUGIN_ROOT}/git-hooks/lint.sh --resolve:*)"
shell: bash
---

# Setup

## Pre-computed context

`check`'s tool probes ran at load time. Read these rows instead of re-issuing them; each shows the
tool's path when present, or `absent` when missing:

- `jq`: !`command -v jq 2>/dev/null || echo absent`
- `node`: !`command -v node 2>/dev/null || echo absent`
- `shellcheck`: !`command -v shellcheck 2>/dev/null || echo absent`
- `shfmt`: !`command -v shfmt 2>/dev/null || echo absent`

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
reports, `apply` resolves. Shell formatting and linting are two concerns. The hooks run only the
plugin's shipped adapter for each, where that tool's own config governs the file, and otherwise
nothing; they never run a command from the repository's bash record (`docs/conventions/ecosystems/bash.yaml`),
which `/toolchain:lint` (if enabled) and `/toolchain:check` (if enabled) run on request. The only consumer-project files this
plugin writes are its git-hook entry copies (`apply install-git-hooks`); the record is written by
`/toolchain:setup apply bash` (if enabled), never here. The tunables are the native `userConfig` options (the
on/off toggle and the gitignored-file switch).
Every prerequisite is a `PATH` binary the plugin never bundles, and the plugin never installs
system packages, so the rest of `apply` is guidance-only. It never modifies user settings or the
plugin cache.

Action routing: no argument or `check` runs the check; `check inspect` runs only the
`check inspect` section; `apply` runs the check first, then
offers remediation guidance. Both are non-interactive. When the action is given, run it without asking.
`apply install-git-hooks` asks only where its section says to.

## `check` (read-only)

The edit hook (`${CLAUDE_PLUGIN_ROOT}/hooks/bash-format.sh`), the entries and the resolver they
share are the single source of truth for what the plugin requires and how it resolves things;
step 4 asks the resolver itself.

**Read it first.** Open `${CLAUDE_PLUGIN_ROOT}/hooks/bash-format.sh` with the Read tool before
any probe. Probe what it actually does, don't recite this file. Then read the
pre-computed tool rows, run the remaining probes via Bash, and report a PASS/FAIL/INFO
table with one remediation line per FAIL. Do not modify anything.
Read each option value from this text; never put a `${user_config.*}` string in a shell command.
Open plugin files by the `${CLAUDE_PLUGIN_ROOT}` paths this skill names; never Glob or Grep the plugin directory.

When the plugin's toggle is disabled, every prerequisite absence except `node` downgrades from
FAIL to INFO. The hook exits through its enabled-gate before probing anything, so a deliberately
disabled plugin is not broken. Report the probes informationally and note that re-enabling
restores the FAIL semantics. A missing `node` stays FAIL in either state: every hook row launches
`node`, and the gate runs inside `hooks/exec-bash.mjs`. A tool the git pre-commit entries need keeps
the grade it gets with the toggle on while those entries are installed (step 10 reports it as a
`tool` line beside an `ok`, `stale` or `modified` entry): the entries run at commit outside Claude
Code and read no toggle.

1. **Bash version.** Check against the hooks' floor, Bash 3.2 or newer (`${CLAUDE_PLUGIN_ROOT}/hooks/hook-file-path.sh`).
2. **`node`.** The pre-computed `node` row. FAIL if absent: every hook row launches through
   `node hooks/exec-bash.mjs`, so without `node` the hook does not launch and no shell edit is
   formatted in the session (`${CLAUDE_PLUGIN_ROOT}/README.md` Requirements).
3. **`jq`.** The pre-computed `jq` row. FAIL if absent: the edit hook does nothing, since it
   reads the file paths with `jq`, and the `format` entry cannot run its subscript guard.
4. **What each concern resolves to.** From the repository root run
   `sh "${CLAUDE_PLUGIN_ROOT}/git-hooks/format.sh" --resolve` and
   `sh "${CLAUDE_PLUGIN_ROOT}/git-hooks/lint.sh" --resolve`. Each prints one row: plugin, concern,
   source, tool, found, detail, tab-separated. It reads the adapters' configs and runs nothing.
   Append repository paths (`--resolve scripts/a.sh lib/b.bash`) for one row per file, since each
   adapter's config walk can answer differently per file; the detail column then names the config
   that governs that file and the binary that would run, or why nothing resolved. Each adapter's
   own rules (which config opts a file in, where its binary comes from) are in
   `${CLAUDE_PLUGIN_ROOT}/git-hooks/adapters.sh`, and the format opt-in test is in
   `${CLAUDE_PLUGIN_ROOT}/git-hooks/shfmt-rewrite.sh`: read them to explain why a row names that
   config. Report one line per concern from the rows, never from this text:
   - `adapter:<name>` with found `yes`: PASS, naming the adapter's tool and that its config opted in.
   - found `no`: FAIL; the remediation is the adapter tool's
     `${CLAUDE_PLUGIN_ROOT}/prerequisites.json` install hints (Read that path).
   - `none`: INFO "unresolved": no shipped adapter's config governs the repository for that
     concern, so the hooks run nothing for it. Only format can resolve to `none`: the lint adapter
     needs no config, and its detail says `none (ShellCheck defaults)` when no rc file exists. This is the opt-out by design, so a missing tool for
     an unresolved concern is INFO, not a defect. For format, shell files are then left as written
     rather than rewritten to shfmt's built-in defaults; a bare `[*]` section or a path-only one
     such as `[scripts/**]` does not opt in (`apply` below lists the sections that do).
   A detail saying a bash record exists is INFO beside the row: the hooks never run it, and
   `/toolchain:lint` (if enabled) or `/toolchain:check` (if enabled) runs it on request.
5. **Draft, never write, the record.** When a concern is unresolved, or the person names a tool the
   plugin ships no adapter for, say that the hooks will not run that tool: they run only the shipped
   adapters. Find the repository's own formatter and linter by the steps in
   [reference/ecosystem-resolution.md](../../reference/ecosystem-resolution.md), and draft the
   `fix-cmd` and `lint-cmd` values: each holds `<files>`, `fix-cmd` only formats and `lint-cmd` only
   reports, with findings as `<path>:<line>` lines. Hand the draft to `/toolchain:setup apply bash` (if enabled),
   the one writer of those keys, so `/toolchain:lint` (if enabled) and `/toolchain:check` (if enabled) can run them on request.
6. **Hook options.** Report the effective values. `${user_config.bash_format_enabled}`
   (unexpanded or empty means the manifest default `true`; any value other than `true`
   disables the hook). `${user_config.bash_format_lint_gitignored}` (unexpanded or empty means
   the manifest default `false`): unless it is `true`, the edit hook silently skips an edit to a
   file the repository gitignores, so a user asking why `.work/scratch.sh` was not formatted
   gets this answer.
   Report `git_hooks_auto_refresh` too: `${user_config.git_hooks_auto_refresh}` (unexpanded or empty
   means default `false`). The session-start probe belongs to the `plugin-diagnostics` plugin: without
   that plugin enabled there is no session-start notice, for a missing tool or a stale git-hook copy.
7. **Hook registration.** INFO: confirm the plugin is enabled for this project
   (`/plugin` → Installed) rather than parsing settings files.
8. **Project scope.** INFO: when `CLAUDE_PROJECT_DIR` is set, the edit hook acts only
   on shell files inside it (symlink-resolved membership guard in the shared hook
   library, aware of Windows 8.3 short-name spellings of in-project paths, a
   per-volume property; only volumes with 8.3 generation enabled produce them);
   a `.sh`/`.bash` file written *outside* the project (temp/scratchpad
   dirs) is silently skipped. No lint, no format, no notice. The OS temp tree
   counts as outside even when it sits under `CLAUDE_PROJECT_DIR`, unless the
   project root itself lives under temp. When
   `CLAUDE_PROJECT_DIR` is **unset** (e.g. some headless `-p` sessions) the guard
   falls back to git: a file (symlink-resolved) inside a git working tree is processed, and a file outside
   one, or any file when `git` is not on `PATH` or cannot read the repository, is silently
   skipped. Report this so a green
   `check` is not read as "every shell edit anywhere is covered".
9. **Gitignored files.** INFO: unless `bash_format_lint_gitignored` is `true`, a file the
   repository gitignores (`git check-ignore`) is silently skipped: no lint, no format, no
   notice. A tracked file that matches an ignore pattern stays in scope, and when git cannot
   decide (git absent, no repository, an error) the hook acts as before: the ignore
   test skips nothing, and item 8 decides
   (`hook::gitignored_out_of_scope` in `${CLAUDE_PLUGIN_ROOT}/hooks/hook-git.sh`). Report the item 6
   value beside this.
10. **Git pre-commit entries.** Run `node "${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs" verify`
    from the repository. It lists `format` and `lint`. Each line is `<state>\t<entry>[\t<detail>]`:
    `ok` is PASS, `declined` is INFO (this clone said no; silent at session start), and `missing`,
    `stale`, `modified` or `superseded` is a FAIL whose remediation is `apply install-git-hooks`; a
    `superseded` detail lists what an install under an earlier plugin or entry name left (the single
    entry these two replaced), which that action removes on the user's yes. A
    `tool\t<tool>\tmissing` line means the installed entry cannot run here: list every such tool (the
    entry's resolved tool) with its install method from the
    `${CLAUDE_PLUGIN_ROOT}/prerequisites.json` (Read that path), so a lane or cloud setup script can
    provision it before an auto-mode session commits. Outside a git repository, report INFO and skip
    the step.

When every probe passes, report the result **with the scope caveats** (items 8 and 9).
Never an unqualified "fully operational", which would imply out-of-project shell
edits are covered when they are deliberately skipped.

## `check inspect` (read-only)

Follow [reference/git-hook-decisions.md](reference/git-hook-decisions.md) "check inspect", with `<plugin>` = `bash-format` and
`<install>` = `${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs`.

## `apply install-git-hooks [scope=local|shared]`

Follow [reference/git-hook-decisions.md](reference/git-hook-decisions.md) "apply install-git-hooks", with `<plugin>` =
`bash-format`, `<install>` = `${CLAUDE_PLUGIN_ROOT}/lib/git-hooks/install.mjs`, `<verify-step>` = `check` step
10, and the entries `format` and `lint`.

The `format` entry rewrites: at commit it formats the staged shell scripts the shfmt adapter
governs and stages the result, so tell the user that a commit can change the files it contains,
and that a partly staged governed script is refused untouched. The `lint` entry only reports
findings on the lines the commit adds. A decline of the earlier single entry carries to both.
`verify` does not list a copy of the retired `lint-full` entry, which a clone that installed it
still runs at pre-push; the README's "Git hook entries" names the files to remove, which you
remove with your edit tools on the user's yes.

## `apply` (idempotent)

Run `check`, then for each FAIL point at the resolution. Apart from the git-hook entries above, this
skill installs nothing:

- a resolved adapter's tool missing: the install hints for that tool in
  `${CLAUDE_PLUGIN_ROOT}/prerequisites.json` (Read that path); this skill never installs system
  packages.
- missing `node` / `jq` / Bash: platform install instructions from the README Requirements section.
- a concern unresolved and wanted: say what opts the shipped adapter in
  (`${CLAUDE_PLUGIN_ROOT}/git-hooks/adapters.sh`), with the install hints for its tool from
  `${CLAUDE_PLUGIN_ROOT}/prerequisites.json` when the tool is missing too. For format, an
  `.editorconfig` section naming shell files (`[*.sh]`, `[*.bash]`, or `[*.{sh,bash}]`, including
  path-prefixed forms like `[**/*.sh]`) opts the repo in; a bare `[*]` or a path-only section such as
  `[scripts/**]` does not. Lint has no opt-in: ShellCheck runs on every shell file, with the
  repository's `.shellcheckrc` when one exists, else the standards repository's (README
  "Configuration"), else its own defaults. This skill writes
  neither file: both are the consumer's, and `.editorconfig` governs every editor and tool in the
  repo, so the choice and the edit belong to the consumer. For a tool the plugin ships no adapter for, `check` step 5's draft, for
  `/toolchain:setup apply bash` (if enabled).
- toggle off or gitignored files wanted: set `bash_format_enabled` to `false` (`true` turns
  the hook back on) or
  `bash_format_lint_gitignored` to `true` through Claude Code's native flow, interactively with
  `/plugin configure bash-format@<marketplace>` or by a headless route, as the marketplace's
  plugin-reconfiguration convention gives them in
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

After pointing at a remediation, re-run the relevant `check` probe live via Bash (a pre-computed row
predates the remediation, so never re-read it) and report its actual result. Report it resolved only
after the rerun probe passes; the reader saying they installed something is not evidence.

Re-running `apply` after everything passes changes nothing and reports "already configured".
That reply states the words "already configured" as written here, beside any summary of the check.

## Next

- Repository wants a tool the plugin ships no adapter for (drafted commands ready): /toolchain:setup apply bash.
- A hook stage over its time budget in `setup check inspect`: /performance:target.

## What this skill does not do

- Run the linter or formatter. Editing any `.sh` or `.bash` file exercises the edit hook end to
  end; `git commit` exercises the installed pre-commit entries.
- Write the bash record: `/toolchain:setup apply bash` (if enabled) does.
- Write the plugin cache, Claude Code user settings, or `pluginConfigs`. Nor the repository,
  beyond the git-hook entry copies, including `.editorconfig` / `.shellcheckrc`. Every
  prerequisite is a `PATH` binary or the native toggle, so remediation is guidance only.
- Download or execute tools during `check` beyond the read-only `command -v` presence probes.

## Gotchas

- **`ENAMETOOLONG` when grepping the plugin cache.** Installed plugins run from a
  long, nested cache path (its layout:
  [find plugins on disk](https://code.claude.com/docs/en/plugins/loading#find-plugins-on-disk)).
  Piping a `grep`/`rg` over the long absolute path to `hooks/hook-file-path.sh` (or another bundled file) can spawn-fail with
  `ENAMETOOLONG` on some hosts. Read the file directly rather than passing the full
  cache path on the command line.
- **`check` PASS ≠ every shell edit is covered.** When `CLAUDE_PROJECT_DIR` is set
  the hook is project-scoped (probe 8): shell files written outside it are silently
  skipped, so a fully green `check` still does not cover out-of-project edits. (When
  `CLAUDE_PROJECT_DIR` is unset the scope is any git working tree. See probe 8.)
- **A missing tool is FAIL only for a resolved concern.** A missing `shfmt` or
  `shellcheck` is a FAIL only when step 4 resolves that concern to its adapter; for an
  unresolved concern it is INFO, not a defect. Read the `--resolve` rows before calling a
  missing tool a failure.
