# Changelog

All notable changes to the `go-format` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [4.1.16] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `.shared-files/standards/components/lefthook/lib/missing-tool.sh`, `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [4.1.15] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `skills/setup/SKILL.md`.

## [4.1.14] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/git-hooks/standards-check-lib.sh`.

## [4.1.13] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/su-apply-headless-toggle-off-configures/prompt.md`.

## [4.1.12] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [4.1.11] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/git-hooks/resolve-tool.sh`, `lib/references/ecosystem-resolution.md`, `lib/references/plugin-reconfiguration.md`.

## [4.1.10] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The git-hook check library is the exact copy of the standards one (`standards-check-lib.sh` and `missing-tool.sh`). `check-lib.sh` only adds `SKIP_PLUGIN_GIT_HOOKS`, which `--resolve` runs and `CHECKS_NO_BYPASS=1` ignore. An installed hook copy reports `stale` until it is refreshed.
- A push to a remote without a default branch checks the whole branch instead of skipping it with a notice.
- The message for a missing tool says that bypassing the hook is not a fix.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

- The shared readers of the standards repository are restructured. The output of this plugin is the same.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Removed ShellCheck `disable` comments that hid no finding. Nothing a user runs changed.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The git-hook check library reads pre-push input with CRLF line ends. The notice that a commit is not in this clone no longer appears for one that is.

- Read ecosystem records from `automation.json#conventions.ecosystems.*` ahead of legacy `docs/conventions/ecosystems/*.yaml`.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- When a tool is missing, the git hook also tells an agent what did not run, and that bypassing the hook is not a fix.

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

- The `setup` skill cites `hooks/hook-path.sh`, the file that states the Bash 3.2 floor, in its Bash version check.

### Fixed

- The note that hooks do not run a record names an organization's record only when its `globs` match a file of the repository.

- Git hook setup recognizes an unedited hook copy as stale, not as locally modified, when an entry with more than eight support files gains files that are already installed. The upgrade then goes on without `--force`.

- Fix `resolve-tool.sh` fallback to repo-root `ecosystem-org-record.sh` in unassembled clones and migrate batch 1 bundle copies to `dist`-branch build assembly.

- The git hooks judge the changed lines of a file whose git attributes name a `textconv` diff driver by their real line numbers. Before, a finding on such a line could pass unseen.
- The check library keeps its two awk programs in `changed-ranges.awk` and `nul-blob-paths.awk` beside it, and a hook with a missing or empty part stops, names the folder and states a repair that also fits an installed plugin. An installed hook copy reports `stale` until it is refreshed.

## [4.1.9] - 2026-12-24

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The shared git-hook library offers the missing-tool message as its own function, so a hook that
  already knows a tool is missing can print it. The message and the exit status are unchanged.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- The ecosystem record that `format.sh --resolve` and setup report may be an organization's record alone. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes. The hooks still never run a record.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [4.1.8] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [4.1.7] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

## [4.1.6] - 2026-12-23

### Changed

- Git-hook installer: verify at session start starts fewer git processes in a clone with no leftover hooks. Output, options and installed files are unchanged.

## [4.1.5] - 2026-12-23

### Changed

- `setup check` reports `git_hooks_auto_refresh`, and says that the session-start notices come from `plugin-diagnostics` and appear only when it is enabled.

## [4.1.4] - 2026-12-23

### Fixed

- The README and hook description now say that the session-start notice for missing tools comes from `plugin-diagnostics`, when that plugin is enabled.

## [4.1.3] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [4.1.2] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [4.1.1] - 2026-12-21

### Changed

- Synced shared helpers (`exec-bash.mjs`, `install.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [4.1.0] - 2026-12-20

### Added

- Added machine-wide `scope=machine` git-hook installer with opt-in repo-hook chaining and uninstall restore, named `SKIP_PLUGIN_GIT_HOOKS` bypass with stderr skip report (honoring `unskippable: true`), and opt-in `git_hooks_auto_refresh` session-start stale refresh.

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [4.0.8] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Split shared git-hook installer into SRP modules (`common.mjs`, `manifest.mjs`, `retirement.mjs`) with no behavior change.

- Extract `detection.mjs`, `dispatcher.mjs`, and `remote.mjs` from the shared git-hook installer with no behavior change.

## [4.0.7] - 2026-12-19

### Changed

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

- Reformatted the git hook scripts with `shfmt` as bash, so a commit that stages one of them passes the shell formatting hook. Only the layout changes, and hook behavior is unchanged.

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [4.0.6] - 2026-12-16

### Fixed

- The setup skill says "edit hook" where it said "batch hook": the hook runs after each Write or Edit.

## [4.0.5] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [4.0.4] - 2026-12-15

### Fixed

- The plugin description and the on/off option say formatting runs after each `Write` or `Edit`, which is what the hook does. They said once per batch of tool calls.

## [4.0.3] - 2026-12-14

### Changed

- **`setup`: "Read it first" opens with reading the hook script with the Read tool before any probe.**

## [4.0.2] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [4.0.1] - 2026-12-09

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.

## [4.0.0] - 2026-12-06

### Removed

- **Breaking:** Removed the `go_format_end_of_turn` option and the `Stop` hook row (`hooks/go-format.sh --end-of-turn` and `hooks/end-of-turn-seen.sh`). Formatting continues via the `PostToolUse` hook on `.go` edits and the git `pre-commit` entry.

## [3.1.0] - 2026-12-05

### Changed

- The session formatter runs from two `PostToolUse` handlers on `Write|Edit`, gated by `if` fields `Edit(//**/*.go)` and `Write(//**/*.go)`, in place of the `PostToolBatch` row. A `Read`, `Grep`, `Glob` or `Bash` call, or an edit of any other file type, now starts no process; a `.go` edit starts one and is formatted right after it. `go_format_enabled`, the opt-in end-of-turn check and what a rewrite produces are unchanged. A legacy `MultiEdit` call is no longer formatted in session, and parallel edits to one file in a single batch can see a rewrite between them.

## [3.0.11] - 2026-12-04

### Fixed

- The setup skill's plugin-philosophy link now points at the document's "Install subactions and refusal" section on GitHub, so it resolves in an installed copy.

## [3.0.10] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-path.sh`, `hook-git.sh`, and `hook-file-path.sh` shared modules in `hooks/go-format.sh` (#20855). No runtime behavior change.

## [3.0.9] - 2026-12-03

### Fixed

- The end-of-turn Stop row now sets `async: true` beside `asyncRewake`, so it runs in the background: on Claude Code 2.1.335 `asyncRewake` alone left the turn waiting for the hook. The exit-2 wake on a finding is unchanged ([#20916](https://github.com/melodic-software/claude-code-plugins/issues/20916)).

## [3.0.8] - 2026-12-03

### Changed

- The end-of-turn Stop row runs in the background (`asyncRewake`), so a turn end no longer waits for it. With `go_format_end_of_turn` on, a file `goimports` cannot parse still exits 2 and wakes Claude with the parse error, once per distinct set of findings in a session: a repeat of the findings it last reported exits 0, so an error Claude cannot fix does not wake it at every turn end. A clean check clears the record, so a finding that comes back wakes Claude again, and a run that skipped a missing tool leaves it. Runs are not serialized, so a late, older clean run can clear a newer record; that costs at most one repeat wake for the same findings. Likewise, a slow older run can wake Claude once about findings a newer run already saw fixed, or overwrite a newer run's record of other findings so those wake Claude a second time; after such a stale wake, a check that exits early because a stop hook is already active leaves the record, so the next return of those exact findings stays quiet until a clean check. The record is a hash per session under the plugin data directory, or the repository's git directory when that is unset; a wake lost at a `-p` teardown or session exit still counts as reported, so resuming that session does not repeat it until the findings change. A headless `claude -p` run ends before the background check reports; the git pre-commit entry still checks at commit ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).

## [3.0.7] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [3.0.6] - 2026-12-03

### Changed

- Git hooks start fewer processes per check: the binary-content test lists only the changed
  paths instead of the whole index or pushed tree, a check with no binary file keeps its
  changed-line list without another awk, and reading a staged file no longer pipes its index
  entry through tr.

- The `PostToolBatch` row starts bash only when a `Write`, `Edit` or `MultiEdit` call in the batch names a file this plugin handles, through the shared launcher's new `--skip-unless-batch-writes` flag. A batch of only reads, greps and globs now costs the `node` launcher alone, even when it reads such a file. What the hook rewrites, and when, is unchanged.

### Fixed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads a copy stamped over an older, shorter asset list as `stale`, not `modified`, when at most 8 of the entry's assets are installed, the stamp matches a subset of them, and each asset the stamp leaves out has an mtime no newer than the script copy. A hand edit to the script, `check-lib.sh`, a stamped asset, or a left-out asset with a newer mtime still reads `modified`. `copy` and `config-hook` judge every entry they copy before the first write, so refreshing one entry's shared `check-lib.sh` no longer makes the other entries in the same run read `modified` and get refused.

- The vendored git-hook installer's `config-hook` no longer deletes a file the same run wrote when a retired entry's script name equals a current entry's script or asset name: it deletes a retired copy only while the file still holds that retired copy or its stub.
- `config-hook` replaces a retired copy with a stub that exits 0, and reports `stubbed`, while a `hook.<plugin>-<entry>.*` git config key outside its own include still runs it, so that hook no longer fails on a missing file; it deletes the stub once no such key remains.
- A retired check whose carrying entry is installed and wired but edited or out of date is said to run through that entry, naming the copy's state, instead of not running until the entry is installed; a carrier no longer wired into its hook manager is still said not to run it. `plan`'s retired `superseded` decision carries the carrier's state as `carrierState` (`missing` for an unwired carrier).
- A lefthook job for a retired entry under a quoted hook key (`"pre-commit":`) or a dotted top-level block (`.common:`) is credited to that key instead of the hook above it.

## [3.0.5] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [3.0.4] - 2026-12-02

### Changed

- `/go-format:setup` `check inspect` and `apply install-git-hooks`: the shared install procedure now lives in `reference/git-hook-decisions.md` beside the decisions table, and the skill names only its own entries and notes.

## [3.0.3] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [3.0.2] - 2026-12-02

### Added

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads an optional `retiredEntries` list (`{ name, event, script, assets?, carriedBy? }`) from `entries.json`. `verify` reports an installed retired entry as superseded drift, naming its stamped copy, its pre-commit.d marker, its lefthook job, its husky line or its git config hook; `copy` deletes the marker and the stamped copy, or replaces the copy with a stub that exits 0 (`stubbed`) while a reported job, line or config hook still runs it, deleting the stub once that wiring is gone; it replaces an edited copy only with `--force` (`refused`). `config-hook` deletes a retired copy in its own directory, keeps an edited one until `--force`, and does so even once the plugin has no config-hook entry left. When `carriedBy` names the current entry on the same event that now runs the retired check, `verify` and `plan` say so, including when that entry is not installed or is declined. A decline of a retired entry does not carry to a current one.

### Changed

- The remote `go-format-remote-format` job runs only when the commit stages a `.go` file; lefthook skips it otherwise, so a commit without such a file starts none of this plugin's entry scripts.

## [3.0.1] - 2026-12-02

### Fixed

- The git hooks' binary-content test reads blobs in binary mode (`awk -v BINMODE=rw`), so a commit or push of a file with CRLF line endings, such as one marked `-text`, goes through on Git for Windows. Before, that build's gawk dropped the CR before each LF, the byte offsets fell short, and the hook blocked the commit or push.

## [3.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [2.3.15] - 2026-11-29

### Changed

- Shared `resolve-tool.sh` synced where this plugin carries it ([#20128](https://github.com/melodic-software/claude-code-plugins/pull/20128)): `standards_repository` is read through the new shared `rt_convention_value` helper, with the same result; no other change to this plugin.

## [2.3.14] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [2.3.13] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.3.12] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [2.3.11] - 2026-11-28

### Changed

- Updated `/go-format:setup` remote-job skip guidance to point at lefthook's `lefthook-local` and `skip` docs instead of naming a hardcoded `lefthook-local.yml` file.

## [2.3.10] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [2.3.9] - 2026-11-28

### Changed

- Trimmed `/go-format:setup` user-invoked frontmatter description (439 -> 140 chars) to a one-line summary without trigger phrasing.

## [2.3.8] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [2.3.7] - 2026-11-27

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_files` leaves out an exact rename (the same blob and mode under a new path), so a pure move is no longer formatted or linted as a changed file. `checks_files --include-exact-renames` keeps the full list for checks whose verdict depends on a file's name or location: the guardrails content scan and reference verify, and the spelling lint. A rename with an edit or a mode change is still listed and judged on its added lines only; a copy, an add and a modify are listed as before.

## [2.3.6] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [2.3.5] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [2.3.4] - 2026-11-25

### Changed

- Shared `resolve-tool.sh` synced where this plugin carries it (https://github.com/melodic-software/claude-code-plugins/pull/18972); no other change to this plugin.

## [2.3.3] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [2.3.2] - 2026-11-24

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_changed_lines` and `checks_added_ranges` take an opt-in `--skip-reindent`, which leaves out an added line equal, leading and trailing whitespace aside, to a line the same file's diff removes (a reindent, or a move within the file). Without it, every added line still counts, so this plugin's checks judge the same lines as before.

## [2.3.1] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [2.3.0] - 2026-11-23

### Changed

- `setup`'s `## Next` names `/performance:target` for a hook stage over its time budget in `setup check inspect`.

## [2.2.3] - 2026-11-22

### Changed

- Setup names `docs/conventions/ecosystems/<ecosystem>.yaml` as the record it drafts commands for, in place of `.claude/ecosystems/`. The hook library's record note also finds a record at `docs/conventions/ecosystems/`; hooks still never run a record's command. The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [2.2.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [2.2.1] - 2026-11-21

### Changed

- **The vendored git-hook installer renders a format and lint pair as one piped lefthook group.** `lib/git-hooks/install.mjs` and the setup skill's `git-hook-decisions.md` now return a plugin's pre-commit `format` and `lint` entries as one `lefthook-config` decision, carrying `entries`, so lint runs after format even under `parallel: true`. This plugin's own entries render as before ([#16911](https://github.com/melodic-software/claude-code-plugins/issues/16911)).

## [2.2.0] - 2026-11-20

### Changed

- The git-hooks remote plan names the git URL of the marketplace the plugin was installed from (its GitHub or git source), so a fork's install fetches the fork; the publisher URL in `entries.json` stays the default when the marketplace has no such source.

## [2.1.6] - 2026-11-19

### Changed

- When the inherited `GIT_CONFIG_COUNT` is not a number, the end-of-turn check still runs no git and passes, and now prints one stderr line saying why.

## [2.1.5] - 2026-11-18

### Security

- The end-of-turn hook runs its git-hook entry (`--worktree`) with `core.fsmonitor=false` and `core.hooksPath=/dev/null` in the child's environment (`hook::git_untrusted_env`, through `GIT_CONFIG_COUNT`), so the entry's git calls no longer start a `core.fsmonitor` command or git hook named in the repository's config.

## [2.1.4] - 2026-11-18

### Changed

- The shared `resolve-tool.sh` adds `rt_git`, the git that format and lint adapters run: `hook::git_untrusted` inside a Claude Code hook, plain git otherwise. This plugin's adapter runs no git.

## [2.1.3] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [2.1.2] - 2026-11-18

### Changed

- The README no longer says which hook filters apply to `PostToolBatch`. It states that the row has no matcher or `if`, and points to the hooks page for what filters a `PostToolBatch` row.

## [2.1.1] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [2.1.0] - 2026-11-18

### Added

- The git-hook entries ship as a lefthook remote (`git-hooks/lefthook-remote.yml`), and
  `apply install-git-hooks scope=shared` prefers it: one `remotes:` entry naming the
  marketplace's root `lefthook-remote.yml` runs them from main, with nothing copied.
- The session-start drift check counts an entry installed through that remote as `ok`.
- A failing remote job prints the per-clone `lefthook-local.yml` skip for that job.
- A remote plan naming the root `lefthook-remote.yml` lists the plugins it turns on and reports
  a missing tool, decline or migration for each of their entries, and `verify` prints a
  `tool` line for each of their entries whose tool is missing.

## [2.0.2] - 2026-11-18

### Changed

- `setup` `check` gives the reason it opens plugin files by path and never runs Glob or Grep over the plugin directory: a search passed the installed plugin's deeply nested cache path can fail to start on some hosts because the path is too long ([#16863](https://github.com/melodic-software/claude-code-plugins/issues/16863)).

## [2.0.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [2.0.0] - 2026-11-17

### Added

- Carries the shared format and lint runner (`lib/git-hooks/resolve-tool.sh`), which picks the plugin's shipped adapter for a file its tool's own config opts in and runs it with file names as arguments; it never runs an ecosystem record's command. No hook of this plugin uses it yet.

- The git-hook installer reads two new `entries.json` fields. `earlierEntries` (`[{"from": <old entry>, "to": [<entries>]}]`) reports what an install of a split or renamed entry left as superseded drift, and carries a decline of the old entry to every entry it became. `resolved: true` on an entry takes its tools from the entry script's `--resolve` rows, which run nothing, so a missing-tool decision names only an adapter tool the repository's own config opts in to. A top-level `ecosystems` list names the ecosystem records the plugin's setup reports.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- Carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`): `/toolchain:setup apply <ecosystem>` is the one writer of an ecosystem record's `fix-cmd` and `lint-cmd`, and a format or lint plugin's setup drafts them for it.

- The batch hook and the git pre-commit entry run the goimports adapter through the shared resolver (`lib/git-hooks/resolve-tool.sh`), still with no consumer-config gate. They never run a command from the repository's go record (`.claude/ecosystems/go.yaml`); `/toolchain:lint` and `/toolchain:check` run it on request, and `setup check` says when a record exists. File names reach goimports as arguments, never as shell text. `go list -m` runs once per directory instead of once per file.
- `setup check` reports what the format concern resolves to, read from the entry's `--resolve` rows (with paths, one row per file), and reports Go linting as INFO: the plugin ships no lint adapter, so the hooks run nothing for it. `setup apply` drafts a `lint-cmd` for `/toolchain:setup apply go` when the repository lints Go, and never writes the record.
- The opt-in end-of-turn check drops only missing-tool lines from what it hands back, so a parse error printed beside one still reaches Claude.

### Removed

- goimports runs with `-format-only`, in session and at commit: it formats and groups and orders imports, and no longer adds a missing import or removes an unused one, which are lint fixes. A repository that relied on that applies it itself.
- The `goimports-format` git-hook entry is renamed `format`. Installed copies, lefthook jobs and the `checks.go-format.goimports-format.declined` key change; `setup check` reports an installed `goimports-format` copy as superseded, `apply install-git-hooks` retires it, and a decline of `goimports-format` carries to `format`.

## [1.2.0] - 2026-11-16

### Added

- `setup check inspect` lists what runs at each git hook stage in the repository, under whichever hook manager it uses (plain hooks, husky, Husky.Net, lefthook, git config hooks, or a hook no manager owns), and times this plugin's own entries that change no files, from installed copies that still match what the plugin ships, on the staged set, a message file or the branch against its upstream. Every other hook, an edited, forged or older copy, and a git config hook the repository disables is listed as not run, with the reason; a script path outside the work tree and the hooks directory is never followed. The installer's new `inspect` action is read-only.
- The git-hook installer detects Husky.Net (`.husky/task-runner.json`) as husky with `variant: "husky.net"`, so it installs as husky does, and `inspect` lists the Husky.Net tasks a `husky run --group` or `--name` line selects.
- Setup's `husky-config` decision says how to create a new `.husky/<event>` under Husky.Net: with `#!/bin/sh`, executable and staged at mode 100755, since git runs that file directly there and skips one that is not executable.

## [1.1.14] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

## [1.1.13] - 2026-11-15

### Changed

- The README no longer names `spelling` as a formatter that needs repository configuration, and the setup skill drops capital-letter emphasis.

## [1.1.12] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [1.1.11] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [1.1.10] - 2026-11-14

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: the changed-line ranges no longer read an added line starting `++ b/` as a file header, so findings in the hunks after it stay with their real file.

## [1.1.9] - 2026-11-14

### Fixed

- **The pre-commit check re-stages the Go files goimports rewrites without putting their paths on git's command line.** With many staged Go files, that list could pass the 32,767-character Windows command-line limit, and the rewritten files were then left unstaged. The shared `check-lib.sh` helper `checks_restage` now lists the unstaged changes once and gives `git add` the paths on stdin, which needs git 2.25 or later. A failed git call there now fails the hook instead of passing.

## [1.1.8] - 2026-11-14

### Fixed

- The pre-commit and pre-push checks now test the changed files for binary content with a fixed number of processes instead of three per file. Each check reads the index, or each pushed tip, through one listing and one `git cat-file --batch`, and reads work tree files with no extra process. On Windows, a commit that staged a few hundred files spent minutes starting git once per file. A file still counts as binary only when its first 8,000 bytes hold a NUL byte, whatever its attributes say. Installed hooks report drift until reinstalled.

## [1.1.7] - 2026-11-14

### Fixed

- A merge commit no longer formats or lints the files the merge takes unchanged from another parent: the pre-commit file list skips a path whose staged entry equals a merge head's. Installed hooks report drift until reinstalled. A merge the old hook already formatted keeps those files listed; restore them from the merge head or redo the merge.

## [1.1.6] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [1.1.5] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [1.1.4] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.2.2] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [1.1.3] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.1.2] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.1.0] now name the Python formatting plugin `python-format`, its current name.

- References to the Python formatting plugin use its new name, `python-format`.

## [1.1.1] - 2026-11-12

### Changed

- References to the spell-check plugin use its new name, `spelling`.

- Corrected in place: the released entries [0.2.8], [0.1.0] now name the spell-check plugin `spelling`, its current name.

## [1.1.0] - 2026-11-12

### Added

- A plugin can declare its former names as `earlierNames` in `git-hooks/entries.json`, and the git-hook installer then finds what an install under one of those names left: copies, `<event>.d/` markers, lefthook jobs, config-hook copies and keys, and decline keys. `verify` reports them as `superseded` drift, a decline under the earlier name still counts as declined, and `plan` returns them as a `superseded` decision that `apply install-git-hooks` removes on the user's yes, carrying this clone's resolved decline or opt-in to this plugin's key in its local config. A decline line under the earlier name in a system or global config file is reported with the command to remove it, never edited, since other clones may rely on it.

## [1.0.23] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.0.22] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.21] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.0.20] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.19] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.0.18] - 2026-11-11

### Changed

- The setup skill's reconfiguration guidance keeps its decisions (reconfigure through the native configure flow, never uninstall to reconfigure, recheck in a fresh session) and now points at the plugin-reconfiguration convention's "The routes" and "Caveats" sections and the plugin CLI reference's `plugin configure` section instead of restating the headless command, its version floor and failure signals, and drops any claim that option values are fixed at session start or skill load, which the docs do not state.
- The setup skill's pre-computed context keeps its fallback for a row showing the `disableSkillShellExecution` placeholder and adds a pointer record to the skills docs' "Inject dynamic context" section, where that placeholder text is documented.
- Eval cases that graded the removed reconfiguration wording now grade the decisions: the native configure route, the option key and value, a pointer at the convention, no uninstall, and the fresh-session recheck.
- The plugin now ships a generated copy of the plugin-reconfiguration convention at `reference/plugin-reconfiguration.md`, and its skills link that copy by relative path, so an agent without network access can read the routes and caveats the skills point at.
- The setup skill tells the agent to read the convention's routes and caveats sections and print what they give (the fallback route, its behavior on an already-installed plugin and the scope to pass), leaving out the verified-version record, rather than only naming the sections.

## [1.0.17] - 2026-11-11

### Fixed

- The `setup` skill's git-hook decisions reference no longer restates when husky sets `core.hooksPath`; the `husky-install` row keeps its action: tell the user to run the project's install.
- `setup check` no longer downgrades a tool the git pre-commit entry needs to INFO while the plugin's toggle is off and that entry is installed: the entry runs at commit outside Claude Code and reads no toggle, so the tool keeps the grade it gets with the toggle on.

## [1.0.16] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.15] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.14] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.13] - 2026-11-11

### Changed

- The `setup` skill's `apply install-git-hooks` step now lists every result the installer's `copy` prints (`installed`, `refreshed`, `unchanged`, `refused`, `blocked`, `unsafe-path`, `stage-failed`) and what each means.
- `setup`'s "does NOT do" list now names the read-only `goimports -h` probe and the installer commands `check` and `apply` run, instead of claiming no tool runs.

No behavior change.

## [1.0.12] - 2026-11-09

### Changed

- Shared `check-lib.sh` synced where this plugin carries it ([#14868](https://github.com/melodic-software/claude-code-plugins/pull/14868)); no other change to this plugin.

## [1.0.11] - 2026-11-09

### Changed

- Internal simplification, no behavior change.

## [1.0.10] - 2026-11-09

### Changed

- Simplified the vendored git-hook check library and installer. They behave the same, but a git-hook copy you already installed shows as stale until setup refreshes it, because the copy's stamp covers the library's text.

- Simplified the internals of the hook launcher; its behavior is unchanged.

## [1.0.9] - 2026-11-09

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** The builtin JSON field readers share one key-depth check, and three helpers drop redundant steps.

## [1.0.8] - 2026-11-09

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it (#14227): `HOOK_TELEMETRY_SINK=@harness-ops` sends this plugin's hook telemetry to the harness-ops reference sink, and any other value starting with `@` is reserved and skipped. No other change to this plugin.

## [1.0.7] - 2026-11-06

### Changed

- The shared `exec-bash.mjs` launcher has a `--bps-seed <hook-utils.sh>` flag. On Windows it parses a Bash or PowerShell call's command once with shfmt and jq and hands the result to the script, so Git Bash does not fork the processes of that parse. The flag is inert on other platforms, and an inherited result is always dropped (#6634).

## [1.0.6] - 2026-11-06

### Changed

- Shared `hook-utils.sh` synced where this plugin carries it: an opt-in shfmt parse memo that only the guardrails Bash dispatcher turns on (#6634); no change to this plugin's behavior.

## [1.0.5] - 2026-11-05

### Fixed

- `setup check` cites the Bash 3.2 floor's source by its plugin-root path, matching its own rule to open plugin files only by those paths.

## [1.0.4] - 2026-11-05

### Fixed

- `setup check` tells the model to read option values from the rendered skill text and never put a `${user_config.*}` string in a shell command. Its Bash step now states the hooks' Bash 3.2 floor from `hooks/hook-utils.sh`, instead of pointing at the README.
- `setup check` names `prerequisites.json` by its path under the plugin root, so the model reads it instead of searching the plugin directory.
- `setup check` opens plugin files by the paths it names and never searches the plugin directory.

## [1.0.3] - 2026-11-04

### Changed

- The setup skill's eval suite moved from `skills/setup/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`: seven `su-*` cases with scaffolded repositories, converted from the seven legacy cases ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

## [1.0.2] - 2026-11-04

### Changed

- The shared `hook-utils.sh` reads Bash commands from `shfmt --to-json` (`hook::bash_parse_segments`
  keeps its callback and `HOOK_SEG_*` contract), and the hand-written segmenter is removed. It
  refuses the call when shfmt or jq is missing, fails, runs past 5 seconds, or rejects the text
  (an unclosed here-doc, for one, which bash runs with a warning), and the refusal names which of
  those happened, quoting shfmt's syntax error. It uses a shfmt in `~/.local/bin` when PATH has
  none. The 5-second bound is the `read -t` builtin, so a parse forks the same processes on every
  run and needs no `sleep` or `timeout` command.

## [1.0.1] - 2026-11-04

### Changed

- The README no longer spells out Go's generated-code marker or what `goimports` knows about
  it; the skip-generated-files rule and the header-before-marker case stay, with a pointer to the
  `go generate` section.
- The `goimports` requirement no longer carries the install command or the toolchain and
  `GOPATH` notes. It keeps that `goimports` must be on `PATH`, is never downloaded, and that the
  batch row skips and the SessionStart probe reports when it is absent, with a pointer to the
  `goimports` docs.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`.

## [0.9.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.9.2] - 2026-11-02

### Changed

- The vendored git-hook check library now counts only the lines a merge's conflict resolution adds
  as a merge commit's changed lines. This plugin's own hooks do not read changed lines, so they
  behave as before.

### Fixed

- The shared `hook-utils.sh` Bash command parser keeps a `#` right after the closing `)` of an
  array assignment, an extglob, `$(…)`, `$((…))`, `<(…)` or `>(…)`, or after a closing backtick,
  in its word, as Bash does, instead of reading it as a comment that hid the rest of the line.
  Those frames now stay open across `;`, `|`, `&` and newlines inside them, a `case` pattern's
  `)` no longer closes one, and `case` or `esac` inside arithmetic is read as a variable name.
- A comment, a quote of any kind, a here-doc delimiter or a here-doc body inside backticks now
  ends at the closing backtick, as in Bash; an escaped backtick does not close it, and outside a
  comment or quote it opens or closes a nested substitution whose commands are read.
- Case statements follow Bash's pattern-position rules: a pattern spelled `case` opens nothing,
  `esac` after `|` is a pattern, `case x in esac` closes on one line, and `\;;` is a word and a
  `;`, not a clause end, and a pattern word that starts with `$(…)`, a backtick or `@(…)` is
  the first pattern word. Inside an extglob or arithmetic a `#`, `<` or `>` is literal text.
- `((…) )` and `$((…) )`, which Bash re-reads as nested subshells, are read as commands with
  real redirections, not as arithmetic. The parentheses of a `[[ … =~ … ]]` regex are regex
  text, not an array assignment.
- A here-doc takes its body only at a newline on the level where it was read, so one read
  before a `$(…)`, backtick, `a=(…)` or `@(…)` that spans lines takes its body after the line
  where that construct closes; a syntax error inside `a=(…)` cancels the line's here-docs.
- For `!(x)#` and `f@()#`, where the `#` is literal with `shopt -s extglob` and a comment
  without it, the parser now reports the commands of both readings, and `HOOK_HEREDOC_BODIES`
  lists each here-doc body once, in source order.

## [0.9.1] - 2026-11-02

### Fixed

- **A shared git-hook install stages every copy that starts with a shebang as `100755`.**
  `install.mjs copy --scope shared` staged the check lib and shebang assets at `100644` and wrote
  them `0644` on disk, which a consumer's hygiene check rejects. Copies with a shebang are now
  executable on disk and in the index, every other copy is `100644`, and a rerun repairs a copy
  whose exec bit is wrong
  ([#9426](https://github.com/melodic-software/claude-code-plugins/issues/9426)).

## [0.9.0] - 2026-11-02

### Changed

- The `SessionStart` probe and node-notice rows are gone (#6633): `prerequisites.json` declares `session_probe`, and harness-ops' one `SessionStart` runner starts this plugin's probe, so a missing tool or a drifted git-hook entry is still reported at session start while harness-ops is enabled. A missing `node` is reported by harness-ops' row.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.8.12] - 2026-11-01

### Fixed

- The shared git hook library this plugin carries now fails a hook when git or awk fails while it lists the changed lines or filters findings to them. This plugin's hook does not use that scan, so its behavior is unchanged.

## [0.8.11] - 2026-10-30

### Changed

- The setup skill's reconfiguration short form names `claude plugin configure go-format@<marketplace> --values-stdin` as the preferred headless route and the `claude plugin install --config` rerun as its fallback before Claude Code 2.1.285, and carries the scope and failure-signal caveats for both routes, per the plugin-reconfiguration convention. The headless toggle-off eval expects that order.

## [0.8.10] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.8.9] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.8] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.8.7] - 2026-10-30

### Changed

- Shared `install.mjs` synced where this plugin carries it: the vendored git-hook installer gains
  a `config-hook` action for `commit-msg` entries, which this plugin has none of; its own entries
  install and verify as before
  ([#9775](https://github.com/melodic-software/claude-code-plugins/issues/9775)).

## [0.8.6] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.8.5] - 2026-10-28

### Changed

- The `remotes:` entry `install.mjs plan --scope remote` writes into a consumer's `lefthook.yml` now sets `refetch_frequency: 1h` instead of `24h`, so a hook fix merged to `main` reaches each clone's commits and pushes within an hour. A consumer that already committed the entry keeps `24h` until it edits the line.

## [0.8.4] - 2026-10-28

### Fixed

- A git-hook entry installed before its manifest listed an asset now reads `stale` rather than `modified` in `verify` and `plan`, so `copy` refreshes it and adds the asset without `--force`. Deleting an asset the install's stamp covers still reads `modified`.

## [0.8.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.8.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.8.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.8.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.7.8] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.7.7] - 2026-10-26

### Added

- The git-hook installer's shared plan (`lib/git-hooks/install.mjs plan --scope shared`, plain hooks, `core.hooksPath` not yet `.githooks`) returns a `shared-entries` decision before `hooks-path`, listing what setting `core.hooksPath` would also run that this plugin did not install: `<event>.d/` markers other than its own, any `.githooks/*.pre-checks` hook, any other hook file there that is not the dispatcher, and every tracked file under `.githooks/local/` ([#7613](https://github.com/melodic-software/claude-code-plugins/issues/7613)). Setup shows the list and sets `core.hooksPath` only on the user's yes. With none present the plan is unchanged.

## [0.7.6] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.7.5] - 2026-10-25

### Fixed

- **Git hook entry:** `goimports-format.sh` starts under `sh` and starts no `bash` by name, which on Windows can be System32's WSL launcher. The vendored check lib reruns it under the first bash on `PATH` outside System32; with none, bash is a missing tool under the check-placement contract (`checks.skipmissing`, else fail for an agent and a notice for a person). The vendored installer's plain dispatcher runs an entry that starts `#!/bin/sh` with `sh` (an older copy by its own first line until it is refreshed), its lefthook and husky run lines read `sh <path>`, and it replaces a dispatcher an earlier release wrote instead of refusing it as modified. Rerun `/go-format:setup apply install-git-hooks` to pick it up ([#9774](https://github.com/melodic-software/claude-code-plugins/issues/9774)).

## [0.7.4] - 2026-10-24

### Changed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) accepts an optional `remote` block in `git-hooks/entries.json` and a `plan --scope remote` that returns a lefthook `remotes:` entry for it; a plugin without the block behaves as before, and `copy --scope remote` is a usage error.

## [0.7.3] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [0.7.2] - 2026-10-20

### Added

- The bundled git-hook check library's `checks_file_text` takes `--tip` and, in pre-push mode, reads a path from the tip of the pushed range that changed it; the new `checks_regular_file` reports whether the path is a regular file in the same place.

### Fixed

- The shared git-hook check library reads the range diff with `--text`, so a tracked `-diff` attribute no longer hides a text file's added lines from a check, and drops a file whose content holds a NUL byte in its first 8000 bytes, so binary content never reaches a check as changed lines.

## [0.7.1] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.7.0] - 2026-10-18

### Added

- Git-hook drift notices honor a decline key at any git config scope: `decline --global` declines an entry in every clone, `checks.git-hooks.declined` set true declines every entry of every plugin, and an entry's own key set to `false` in a clone opts it back in.

### Changed

- Setup links the marketplace adoption guide for what each install scope means to the user.

### Fixed

- The setup git-hook decisions reference now covers the `unsafe-path` decision and the fuller `modified` case the installer reports, and is generated from one shared source so it no longer falls behind.

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.6.1] - 2026-10-16

### Fixed

- The pre-push range reader treats an all-zero object id of any width as zero, so in a SHA-256 repository a new branch is checked from its merge-base and a deletion is skipped instead of the hook checking nothing.

## [0.6.0] - 2026-10-16

### Added

- A git pre-commit entry, `goimports-format`, that runs `goimports -w` over the staged Go files, re-stages them, refuses a partly staged file untouched, and blocks a commit only for a file goimports cannot parse, naming its line. A staged file since deleted from the work tree is parsed from the index, never rewritten or recreated. `/go-format:setup apply install-git-hooks [scope=local|shared]` registers it with lefthook, husky or plain git hooks, and `check` reports its drift.
- The opt-in `go_format_end_of_turn` option: when a turn ends, the uncommitted Go files are parsed without rewriting, and a file goimports cannot parse is handed back, at most once per turn.
- The SessionStart probe reports a missing, stale or edited git-hook entry once per session.

### Changed

- The per-edit `PostToolUse` row is replaced by one `PostToolBatch` row that runs `goimports -w` over every Go file a batch wrote, once, and prints nothing. A syntax error no longer reaches Claude on each edit; the pre-commit entry reports it.
- A file under `.githooks/` is never rewritten, and a file that only a `Read` named is never rewritten.

### Removed

- The per-edit syntax-error report, the rewrite disclosure, the missing-goimports notice on edit (the session-start probe still reports it), and the `SessionStart` row that reset the findings digest.

### Fixed

- A Go file whose block comment is followed by code on the same line, such as `/* license */ package p`, is no longer taken as generated because of a later `// Code generated ... DO NOT EDIT.` comment, matching `go/ast.IsGenerated`; it is formatted and checked like any other file.

## [0.5.14] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`.
- Vendored the shared git-hook installer and check lib under `lib/git-hooks/`; nothing uses them until this plugin ships its own git-hook entries.

## [0.5.13] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Replace restated Claude Code docs text with pointer records (exact section anchor, as-of date, recheck trigger) in the check skill and the README.

### Fixed

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The setup skill loads under `claude -p` again.** Each pre-computed tool probe was a brace group
  holding a quoted fallback (`{ command -v jq 2>/dev/null || echo "absent"; }`), which Claude Code's
  shell permission check refuses (`Contains brace with quote character (expansion obfuscation)`).
  Outside auto mode that aborts the whole skill with no output and exit 0. The rows are now
  `command -v <tool> 2>/dev/null || echo absent`, which render the same value, and each `command -v`
  probe is pre-approved in the skill's `allowed-tools`, without which the render still aborts in
  default permission mode. Probed headless on Claude Code 2.1.296.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.5.12] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.5.11] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** The shared `hook-utils.sh` copy picks up recheck triggers on its upstream records.

## [0.5.10] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.5.9] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.5.8] - 2026-10-04

### Changed

- **Hook text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** A syntax error reads `go-format: <file> has a syntax error:` and each line drops goimports' absolute path prefix. An unchanged report on a re-edit sends nothing; it is sent again after a clean run, or after compaction or `/clear`, which a new `SessionStart` `compact|clear` row handles. A goimports break reads `go-format: goimports failed on <file>:`. The rewrite notice reads `go-format: reformatted <file>.`. The missing-goimports notice is composed from `prerequisites.json`, with the install route on the user's copy only, and its `degrade` text drops "edits still go through".

## [0.5.7] - 2026-10-04

### Changed

- The SessionStart node-notice and formatter probe rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.5.6] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.5.5] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing hook tool goes to the user only, and names where the hook looks for it; the model hears of it at the hook's first skip. The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [0.5.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.5.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.5.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.5.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.5.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/go-format:check` and is silenced by the plugin's kill switch. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.

## [0.4.27] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs`, `rewrite-guard.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  Each is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copies.

## [0.4.26] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list, with a `degrade` line per entry ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.
- The `SessionStart` row runs `lib/prerequisites.mjs probe` behind the same `--run-if-unset-or-true` kill-switch gate, and `hooks/probe-prerequisite.sh` is deleted. The notice text, its once-per-session latch shared with the per-edit hook, and its silence when the kill switch is off are unchanged; the hook test suite asserts each.

## [0.4.25] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.4.24] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.4.23] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.4.22] - 2026-10-02

### Changed

- The `go_format_enabled` option title reads "Format on edit", naming what the hook does instead
  of repeating the plugin name, per the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`).

## [0.4.21] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.4.20] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.4.19] - 2026-10-01

### Changed

- Dropped citations of the removed topic-docs convention and the `docs/specs` tree.

## [0.4.18] - 2026-10-01

### Changed

- **The setup skill, its evals and the hook test describe the missing-`jq` notice as once per session and agent.** The notice is shown once per session and agent and renewed every eighth skip; the wording said once per session.

## [0.4.17] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks run it, so `/claude-ops:prerequisites` now reports a missing `node` and names `/go-format:check`, which probes it.

## [0.4.16] - 2026-10-01

### Changed

- **`prerequisites.json` declares `jq`.** The hook skips without it, so `/claude-ops:prerequisites` and the SessionStart probe now report a missing `jq` and name `/go-format:check`, which probes it. `/go-format:check` runs its probes through Bash, jq included.

- **The SessionStart probe reports every missing tool in one hook document.** With `jq` declared beside the formatter, a host missing both used to print two JSON documents, which Claude Code cannot read as one hook result.

## [0.4.15] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.4.14] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.4.13] - 2026-09-30

### Changed

- Test-only: the hook suites assert the telemetry envelope through the schema-driven `check_envelope` in the shared test helper `hooks/hook-test-sink.sh` instead of a transcribed field list. No behavior change.

## [0.4.12] - 2026-09-30

### Changed

- README and `/go-format:setup check` state that the SessionStart probe reports a missing `goimports` wherever the plugin is enabled and `go_format_enabled` is not `false`, including a repository with no `.go` files.

## [0.4.11] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change.

## [0.4.10] - 2026-09-29

### Changed

- The setup skill's install refusal cites the shared refusal reasons in `docs/plugin-philosophy.md` instead of a plugin-specific rationale.

## [0.4.9] - 2026-09-29

### Fixed

- The setup skill's rerun caveat passes the scope `claude plugin list` reports (`user` from the home directory), per the plugin-reconfiguration convention.

## [0.4.8] - 2026-09-29

### Changed

- Test-only: the hook suites use the shared telemetry-sink test helper `hooks/hook-test-sink.sh` instead of an inline copy. No behavior change.

## [0.4.7] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.4.6] - 2026-09-29

### Fixed

- The session-start prerequisite probe honors `go_format_enabled`: with the kill switch off, no `goimports was not found` notice appears.

### Changed

- README and the setup skill state the `go_format_lint_gitignored` exemption (gitignored files are skipped by default; a tracked file matching an ignore pattern stays in scope) and no longer describe the hook as unconditional. The setup `check` action reports the option's effective value, with a matching eval.
- The setup skill's toggle-off step prints the reconfiguration convention's short form: pass `-s user` (not a scope copied from `claude plugin list`), never uninstall to reconfigure, next-session observation, read the output rather than the exit code.
- README Requirements and the setup `check` action declare Node.js: every hook row launches through `node hooks/exec-bash.mjs`, so without node the hooks do not start. A missing `node` stays a FAIL when the toggle is off, and a PASS on the shell probe does not establish that hooks launch.
- Corrected released entries, declared here: 0.3.62, 0.3.63, 0.4.2 and 0.4.3 now read "Shared launcher/library sync; no change to this plugin's behavior", since they describe shared code this plugin never calls (or, for 0.4.2, hook rows an earlier entry already changed); 0.4.1 drops the sentence that a row needing a shell stays shell form, which no longer holds.

## [0.4.5] - 2026-09-28

### Changed

- **Missing external tools surface to the session, with a model-invocable check (#4240).** A `prerequisite` notice latches once per session and keeps its install route on renewal. The session-start probe reads every tool name, check, and install line from the plugin's `prerequisites.json`. `/claude-ops:prerequisites` reads each plugin's `prerequisites.json` and does not install.

## [0.4.4] - 2026-09-28

### Changed

- README: a missing-tool skip says it fires once per session and agent, renewed every eighth skip, to both Claude and the user ([#4612](https://github.com/melodic-software/claude-code-plugins/issues/4612)).

## [0.4.3] - 2026-09-28

### Fixed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.4.2] - 2026-09-28

### Changed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.4.1] - 2026-09-28

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\\bash.exe`.

## [0.4.0] - 2026-09-28

### Changed

- **A file the repository gitignores is left alone by default** ([#4671](https://github.com/melodic-software/claude-code-plugins/issues/4671)). An edit to a gitignored path, such as a `.work/` scratch file, is now not rewritten by goimports, because a rewrite of an ignored file has no `git checkout` to undo it. Set the new `go_format_lint_gitignored` option to `true` to act on gitignored files again. A tracked file that matches an ignore pattern stays in scope, and any failure to decide (git absent, no repository, a `check-ignore` error) acts as before. The check is `hook::gitignored_out_of_scope` in the shared `rewrite-guard.sh`, which follows `markdown-format`'s gate: it consults the index and clears an inherited `GIT_DIR`/`GIT_WORK_TREE`.

## [0.3.63] - 2026-09-28

### Changed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.3.62] - 2026-09-27

### Changed

- Shared launcher/library sync; no change to this plugin's behavior.

## [0.3.61] - 2026-09-27

### Changed

- **`setup` probes `jq` and `goimports` at load time.** The two `command -v` checks run as
  pre-computed context, so `check` reads the result instead of making two Bash calls. The FAIL rules
  are unchanged, a policy-disabled injection falls back to the Bash probe, and any post-remediation
  re-check still probes live.

## [0.3.60] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.3.59] - 2026-09-24

### Changed

- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.

## [0.3.58] - 2026-09-24

### Fixed

- `hooks/go-format.test.sh`: `run_hook_env` feeds the hook its payload through a here-string instead of a pipe. On the kill-switch case the hook exits before reading stdin. A `printf` still writing then failed on the closed pipe, and `pipefail` failed the case intermittently (#4458). Test only; nothing the plugin ships changes.

## [0.3.57] - 2026-09-24

### Changed

- Hook registrations run `hooks/go-format.sh` through `bash` with `"shell": "bash"`, the #4421
  shape, so each fire no longer execs `/usr/bin/env` (the `#!/usr/bin/env bash` shebang) before
  bash. Hook behavior is unchanged (#4442).

## [0.3.56] - 2026-09-23

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.3.55] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.3.54]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.3.53]

### Changed

- The formatter and lint hook suites fold run_hook onto run_hook_env, drop a dead tool-probe guard line, and extract their repeated jq context reads and trace counts into small helpers; the statusline suites share one run_env; stale narration is trimmed from four hook comments. Every suite's output is byte-identical apart from timings, and the context-zone twins stay identical.

## [0.3.52]

### Changed

- The desktop-notification, eol-normalizer, go-format, and github test suites route repeated invocations through shared runner and counter helpers, the eol-normalizer hook derives its status from the taken message directly, and the education workspace lister and firecrawl updater drop a redundant subshell and conjunct, with identical output.

## [0.3.51]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.3.50]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.3.49]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** This changelog and `skills/setup/SKILL.md` were rewritten. Wording only, with no change to any hook, extension filter, or local-prefix probe. No heading was touched. Where a sibling plugin's changelog carries the same vendored `hook-utils.sh` entry, this copy takes the wording those siblings already settled on, so the fleet converges rather than splitting. The released sections corrected in place are 0.3.37, 0.3.25, 0.3.20, 0.3.18, 0.3.5, 0.3.3, 0.3.2, 0.3.1, 0.3.0, 0.2.9, 0.2.8, 0.2.7, 0.2.6, 0.2.5, 0.2.4, 0.2.2, 0.2.1, 0.2.0, 0.1.1, and 0.1.0: their wording changed, their facts did not.
- **The temp-tree exemption is "deliberate and required" rather than load-bearing**, the wording its sibling plugins share.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md` and every `skills/*/SKILL.md`.

## [0.3.48]

### Fixed

- **Two `jq` processes were spawned per diagnostic-producing edit to build a
  findings document nothing read.** The guard that skips the findings encode
  when no telemetry sink is configured was missing here. The encode now sits
  behind the shared engine's own guard, so it cannot be omitted.

### Changed

- **The hook's exit arms go through the shared `hook::finish`.** Taking the
  rewrite guard's disclosure, emitting telemetry with the arm's verdict,
  emitting exactly one channels document and exiting now happen in one place
  instead of each arm spelling that sequence itself.
- **Running the formatter, accumulating its output, classifying the outcome
  and encoding findings moved behind a shared engine.** This hook states only
  its invocation, its exit-code map and its message text. The missing-binary
  notice comes from the same place as its siblings'.
- **The upward walks for configuration and for a tool binary go through
  `hook::walk_up_to`, which requires a ceiling.** A walk whose ceiling does
  not resolve now stops rather than continuing to the filesystem root, so the
  hook cannot adopt configuration from directories the repository does not
  own. The ceiling is unresolvable only when the repository root is not a
  directory.

## [0.3.47]

### Changed

- **Vendored `hook-utils.sh` tells a hook payload cut short at EOF from
  stdin that is not JSON.** `hook::buffer_stdin` returns a new rc 3 when
  what arrived is a well-formed JSON prefix and the pipe then closed (jq's
  own "Unfinished" parse verdict on an end-of-file read), and rc 2 as before
  for text that never parsed and for a pipe that stayed open past the idle
  bound with an incomplete document (the "timed out before a complete JSON
  payload" line is unchanged; a stall stays fail-closed). New
  `hook::stdin_cut_short_notice` emits the exit-0 notice for callers that
  block on rc 2. The successful stdin path still probes with a direct
  `printf | jq` (no stderr-capturing subshell); the diagnostic jq runs only
  after that probe has failed. None of this plugin's hooks branches on which
  non-zero status the read returned, so their behavior is unchanged; the
  copy is bumped because `scripts/sync-hook-utils.sh` keeps every carrying
  plugin byte-identical.

## [0.3.46]

### Added

- **The suite pins the manifest's `if` row to the script's own extension
  set, and the README states the hook's measured budget share (#3411).** The
  `if` row is what keeps a Write of any other file from spawning the hook
  (Claude Code drops a non-matching handler at match time, before a spawn);
  the script's `case` filter stays as defense in depth, and the new case
  reads every arm of that filter's whole `case` block (each of bash's arm
  terminators, `;;`, `;&` and `;;&`, ends an arm, and the `case "$FILE"`
  re-check must yield the same set), requires every handler in the
  manifest, under any event, to carry the derived row and to sit in a
  PostToolUse group whose matcher is exactly Write and Edit and whose
  command is the plugin's own script, and fails on drift in either
  direction, since an extension the script handles with no `if` row is a
  silent regression, and so is a matcher narrowed to one tool. The README's
  "Hook budget accounting" section carries a Linux-host measurement and
  kernel census per hook-budget rule 1; no hook behavior changes.

## [0.3.45]

### Changed

- **The always-on Write/Edit hook drops leftover helper-capture, basename,
  and `command -v` forks.** `FILE_BASE` is `${FILE##*/}` (and a backslash
  trim); `repo_root_to` / `repo_relative_path_to` write in-process;
  `command -v goimports` is no longer captured. GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). The goimports exec and
  `go list -m` local-prefix probe are unchanged.

## [0.3.44]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks in the command tokenizer
  and path helpers.** `hook::bash_parse_segments` walks `${cmd:i:1}` instead of
  `read -N1` from a process substitution, and `$'…'` bodies decode through
  `ansi_c_decode_to` (`printf -v`) instead of `$(ansi_c_decode)`. `repo_root`
  and `repo_relative_path` gain `_to` forms so a caller does not pay a capture
  subshell around the necessary git process or around builtins-only work.
  GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 5 plain parses plus 5 with a `$'…'` word: 15 clones → 0. Tokenizer
  argv, unresolved-root fallback, and relative-path redaction are unchanged.

## [0.3.43]

### Changed

- **Synced `hooks/hook-utils.sh` drops leftover forks on the stdin and notice
  paths.** `hook::json_escape` no longer pipes through `tr`; `hook::emit_channels`
  writes through `json_escape_to` instead of `$(json_escape)`; the fractional
  `read -t` slice uses a Bash 4+ version check (CHANGES bash-4.0-alpha)
  instead of a TMPDIR probe file; `notice_once`
  reads the marker with `read` and creates or prunes the skip-notice directory
  once per process. GNU Bash runs command substitution in a subshell even for
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). Kernel census `strace -f -e trace=clone,clone3,fork,vfork,execve`
  over 20 calls: `json_escape` 60→0 creations (20 `tr` execs→0);
  `emit_channels` 240→0; `resolve_read_slice_to` 20→0; `notice_once` 79→3.
  Per `buffer_stdin_to` fire: 4→3 creations; PATH-visible `jq` execs unchanged.
  Notice JSON, timeout resolution, and skip-notice latching are unchanged.

## [0.3.42]

### Changed

- **The hook captures stdin with `hook::buffer_stdin_to`.** GNU Bash forks
  a subshell for `INPUT=$(hook::buffer_stdin)` even when the body is only
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash
  that fork is a process. The `_to` form writes the payload in-process
  with `printf -v`. Synced `hooks/hook-utils.sh` also fuses an optional
  JSON completeness check with field extraction so a caller that was about
  to run `jq` twice spends one process. What the hook checks is unchanged.

## [0.3.41]

### Changed

- **The hook locates its own directory and the edited file's directory with
  parameter expansion, not `dirname`.** GNU Bash forks a subshell for every
  command substitution even when the body is a builtin (Command Substitution,
  Bash Reference Manual; https://mywiki.wooledge.org/CommandSubstitution).
  On Windows Git Bash that fork is a process. `${BASH_SOURCE[0]%/*}` and
  `${FILE%/*}` equal `dirname` for every shape those paths take; the empty-strip
  fallback answers `/` at the filesystem root, matching GNU. What the hook
  formats is unchanged.

## [0.3.40]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope this plugin's hook emits, each only when present as a plain
  id, so the claude-ops per-session report lists this hook with no change to
  the hook itself (#3758). `schema_version` reads `1.1`; no hook behavior
  changes.

## [0.3.39]

### Added

- **Telemetry `data.changed`.** The envelope's `data` carries `changed: true|false`,
  the byte verdict the shared rewrite guard already takes for the user-channel
  disclosure: true when goimports rewrote the file, false when the bytes were
  identical. The key is omitted, never guessed, on a skip arm before the
  formatter and when the snapshot could not be taken. This is what fills the
  per-session observability report's "Rewrote" block (#3755). The findings arm
  and the tool-break arm now take the disclosure before they emit telemetry so
  the verdict is known when the envelope is built; stdout is unchanged.
  `docs/conventions/hook-telemetry/data/go-format.schema.json` gains the
  optional key, and the suite pins it on a reformatting run and a no-op run.
  Carries the synced `rewrite-guard.sh` that records the verdict.

## [0.3.38]

### Changed

- **`hooks/go-format.sh` reads its kill switch before sourcing the library.**
  `go_format_enabled` was read through `hook::check_enabled`, which only
  exists once the 2,766-line `hook-utils.sh` is sourced, so a DISABLED hook
  parsed the whole library before learning it had nothing to do. The predicate
  is now inlined above the `source` line, in the one shape
  `scripts/check-killswitch-hoist.sh` pins to `hook::is_enabled` (the gate
  scans PostToolUse rows from this change on, so the order cannot drift back).
  Measured on the Linux CI host on three standalone hooks of this shape, N = 15:
  the disabled path drops from 6.1 to 6.5 ms to 3.1 to 3.2 ms against a 1.8 ms
  spawn floor, so a consumer who turns the hook off stops paying for the
  library. Enabled behavior is unchanged.

## [0.3.37]

### Changed

- **Vendored `hook-utils.sh` drops two `buffer_stdin` startup subshells and a
  `tr` exec on every `repo_root`.** Timeout and slice resolution write into
  caller variables (`printf -v`) instead of `$( )` / process substitution.
  GNU Bash forks a subshell for both even when the body is builtins only.
  `hook::repo_root` strips CR with parameter expansion, the same substitution
  `buffer_stdin` already uses for the payload. New `hook::json_str_object_to`
  builds compact string-field objects without jq, for telemetry data builders
  that only carry strings. Same verdicts; the copy is bumped because
  `scripts/sync-hook-utils.sh` keeps every carrying plugin byte-identical.

## [0.3.36]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.3.35]

### Changed

- **The generated-file scan breaks at the marker instead of one iteration
  later.** Setting `GENERATED=1` was followed by a separate
  `[[ $GENERATED -eq 1 ]] && break` on the next line; the flag is assigned at
  exactly one place, so that test could never be false and the marker match now
  breaks directly.
- **`build_data_json`'s rationale comment is completed to the formatter
  family's canonical text,** following the actionlint precedent. The truncated
  version stopped where the jq fallback drops the tool and path values; it now
  also says why losing them is harmless, since the fallback fires only when
  `jq -n` fails and the envelope is discarded anyway when jq is absent.
  Comment-only.

  Spawn count is unchanged and no jq pipeline was swapped for a helper. The
  suite was run for real rather than accepted as a skip: it no-ops entirely
  when `goimports` is absent from PATH, so the sweep installed the binary and
  ran all 54 assertions, with the baseline byte-identical.

## [0.3.34]

### Changed

- **Two disclosure-take comments move to present tense,** at the syntax-error
  and tool-break arms. Comment-only, proven mechanically rather than asserted:
  two independent comment strippers, one built on shfmt's own bash parser and
  one quote- and heredoc-aware, both yield byte-identical code from either
  revision, and each stripper was shown sensitive by seeded code mutations.
  A 23-case differential comparing both streams, exit code, fixture hashes, the
  tool's argv and working directory, temporary-directory residue and the
  telemetry envelope found zero divergences across 161 artifacts, and all ten
  seeded mutants were caught.

### Known issues

- **The hook suite silently no-ops when `goimports` is absent from PATH,** and
  `affected-tests.sh --run` reports a suite that printed only a skip line as
  passing. The gate therefore cannot distinguish 54 assertions passing from none
  running, so a green selector result is not evidence that this hook was
  exercised. Naming the binary explicitly runs the full 54.

## [0.3.33]

### Changed

- **Vendored `hook-utils.sh` builds the telemetry envelope and reads `file_path`
  with shell builtins.** `hook::emit_telemetry` no longer spawns two jq
  processes, a mktemp and an rm per run: the envelope is assembled in the shell
  as one compact line (the same document jq produced, now `jq -c` shaped), with
  jq kept only as the fallback for a data object the builtin compactor cannot
  prove. `hook::read_file_path` takes `.tool_input.file_path` without jq on the
  well-formed payload shape and resolves the file, project root and temp roots
  with one batched `realpath` instead of one process each. Same verdicts, same
  emitted path, same sink record; phase 4b of the hook-performance program
  (#3623). The copy is bumped because `scripts/sync-hook-utils.sh` keeps every
  carrying plugin byte-identical.

## [0.3.32]

### Changed

- **The hook carries an `if` filter, `Edit(*.go)`.** That is the one extension the hook
  formats, so a Write/Edit of any other file no longer spawns it; behavior on Go files
  is unchanged.

## [0.3.31]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.3.30]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.3.29]

### Fixed

- **Telemetry `data.file` can no longer leak an absolute path (#1133).** The
  hand-copied `FILE_REL` block is replaced by `hook::repo_relative_path` in the
  shared `hooks/hook-utils.sh`, which carries the degrade eight of the twelve
  copies lacked: a path the repo-root prefix strip could not make relative
  (mount or symlink mismatch, cygpath disagreement) now comes back as its
  basename instead of an absolute path embedding the developer's username.
  `FILE_REL` reaches only the telemetry payload here, never the goimports
  invocation, so the lint target is unaffected. Copies stay byte-identical via
  `scripts/sync-hook-utils.sh`.

## [0.3.28]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.3.27]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.3.26]

### Fixed

- **Snapshot leak on the error arms (#3405).** The content-mutation snapshot was
  released only on the clean arm; a run reaching the syntax-error arm or the
  tool-break catch-all leaked one mktemp file. The disclosure now runs through the
  shared `rewrite-guard` lib, whose EXIT trap releases the snapshot on every arm,
  and the error arms now also disclose a rewrite goimports made before failing,
  composed with the diagnostic context into one JSON document.

### Changed

- **Adopted the shared rewrite-guard lib (#3409).** The hand-rolled
  snapshot/compare/disclose/release block is replaced by
  `hooks/rewrite-guard.sh` (synced from `lib/rewrite-guard.sh`); the test suite
  gained snapshot-hygiene and single-document assertions for the error arms.

## [0.3.25]

### Fixed

- **Telemetry stdout-leak assertion was vacuous (#3367).** `go-format.test.sh` claimed the
  telemetry envelope "never leaked into hook's own stdout", but it grepped `$OUT`, last
  assigned by the kill-switch case, whose own assertion proves that capture is EMPTY. The
  telemetry run itself discarded its stdout, so the assertion checked output that run never
  produced and passed unconditionally. It now captures the telemetry run's own stdout and
  greps that, with a preceding guard asserting the capture is non-empty so an empty capture
  can never make the check vacuous again. Verified by mutation: with an envelope echoed onto
  the hook's stdout the old assertion still passed (46/0) and the new one fails.

## [0.3.24]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.3.23]

### Changed

- **Instruction-surface de-slop (#2891, go-format cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.3.22]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.3.21]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- **README:** deduplicated the hand-written option-scoping preamble against the
  generated options block, which already states both facts (#2698).

## [0.3.20]

### Fixed

- **`setup` skill:** the headless reconfiguration route no longer prescribes `claude plugin
  uninstall` + reinstall. That instruction rested on an unversioned claim that `claude plugin
  install --config` is ignored once a plugin is installed, and following it dropped the plugin's
  whole stored `pluginConfigs` entry, resetting every declared option to its manifest default.
  On Claude Code 2.1.240 a plain `claude plugin install … --config` against an already-installed
  plugin prints `already installed` and still writes the value, so that is now the documented
  route, stamped with the CLI version it was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). `apply` also
  now separates the write from its effect: the stored value changes immediately, but the running
  session's hooks keep the `CLAUDE_PLUGIN_OPTION_*` they were handed at session start, so
  verification means rerunning `check` in a FRESH session. A same-session rerun reports the old
  value, which is not a failed write. It never asserts an unobserved change.
- **Docs:** the generated options block's headless route no longer implies `--config` applies
  only at install time, and now carries the CLI version its claim was verified against
  ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)). The block also
  now separates the write from its effect: the value is stored immediately, but hooks are handed
  their `CLAUDE_PLUGIN_OPTION_*` at session start, so a check run in the same session still
  reports the old value and that is not a failed write. Two upstream links that pointed at empty
  backward-compatibility anchors on the settings page were repointed at the headings that hold
  the content.

### Added

- **`setup` evals:** the skill now ships `evals/evals.json`, covering trigger and routing, the
  happy path, the guardrails it must not cross, and the corrected headless reconfiguration
  guidance ([#3111](https://github.com/melodic-software/claude-code-plugins/issues/3111)).

## [0.3.19]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.3.18]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.3.17]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.3.16]

### Fixed

- **Accurate PATH-miss notices with probe latch wording + `PATH probed:` diagnostic (#2732).** Skip is for this edit (probe re-runs; only the notice latches). Names
  Claude Code environment inheritance vs profile PATH; does not probe nvm layouts.

## [0.3.15]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.3.14]

### Changed

- **Content-mutation disclosure contract tests (#1596).** The import-fix suite now
  asserts the `systemMessage` emitted when goimports rewrites a file; hook comments
  document the conformance rationale.

## [0.3.13]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.3.12]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.3.11]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.3.10]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811); widen the valueless-short peel set and keep `-h` value-taking.

## [0.3.9]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811).

## [0.3.8]

### Added

- **Content-mutation disclosure on goimports rewrites (#1596).** When goimports changes a file,
  the hook emits a `systemMessage` naming the path.

## [0.3.7]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

## [0.3.6]

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` returns 2 when jq is present but cannot parse the payload (#2157).

## [0.3.5]

### Changed

- **Shared `hook-utils.sh`: the jq gate now has a fail-CLOSED sibling, and the posture reasoning
  lives at the helper (#2146).** `hook::require_jq` is unchanged and still fails OPEN: one visible
  skip notice per session, then exit 0. That is the correct posture for every hook in this plugin,
  so **nothing in this plugin's behavior changes**. What is new is `hook::require_jq_blocking`, a
  second named function that denies the tool call instead, for the narrow class of guards whose job
  is blocking an irreversible operation (today only two, both in `guardrails`). A sibling function
  rather than a parameter, because a flag's omitted value would default to fail-open and a guard
  whose flag someone forgot would then fail open *silently*, the exact defect #2146 reports,
  reintroduced at the API. The two postures are now argued together in one block above both
  functions, which is what #2146 asked for: previously each call site asserted a posture in a
  comment and nothing where the decision is made explained it. Synced from `lib/hook-utils.sh`.

## [0.3.4]

### Changed

- **Carries the shared hook library's new `hook::is_enabled` predicate.** `hook::check_enabled`
  exits the process when a plugin is gated off, which is correct for a hook but wrong for a
  caller that must keep running afterward. The resolution is now also available as a predicate
  that returns instead of exiting. No behavior of this plugin changes; the version moves so
  consumers receive the updated library.

## [0.3.3]

### Fixed

- **Shared `hook-utils.sh`: `hook::jq_fields` now REPORTS a NUL byte in a payload value
  (#2122).** 0.3.1 stopped a NUL from failing the helper's cardinality check, by stripping every
  NUL out of each value. That keeps the helper working, but stripping also silently rewrites the
  value: `--no-verify<NUL>x` arrives as `--no-verifyx`. A caller that owns a block/allow
  verdict then cannot tell a clean payload from one that carried a NUL, and matches against a token
  the payload never held contiguously. The fact is now reported in a new `HOOK_JQ_FIELDS_NUL` global,
  set on EVERY call including every failure path, so such a caller can fail closed on its own terms.
  It is computed from the values as the payload carried them, BEFORE the strip; strip first and the
  flag would read "0" on every payload. Values themselves are unchanged, still stripped, so a
  scanning caller still sees everything after the NUL. This plugin's own hooks do not consult the
  new global, so their behavior is unchanged. Synced from `lib/hook-utils.sh`.

## [0.3.2]

### Fixed

- **Shared `hook-utils.sh`: `env -S` / `--split-string` no longer hides a whole command from the
  git guards (#2124).** `-S` exists so a shebang line can pass OPTIONS to env
  (`#!/usr/bin/env -S -i prog`), so the words it splits out are env's own arguments. The resolver
  spliced them back into the scan but resumed at the COMMAND dispatcher, which read a leading
  option in the split string as the command NAME and gave up: `env -S '-C <dir> git push --force'`
  resolved to no git at all, so every guard built on `hook::git_resolve_index` skipped the command
  unexamined. Parsing now resumes inside env's own option loop. That also keeps env's single chdir
  slot last-wins across the splice, so `env -C a -S '-C b git …'` reports `b`, matching GNU env.
  Synced from `lib/hook-utils.sh`.

## [0.3.1]

### Fixed

- **Shared `hook-utils.sh`: a NUL byte inside a payload value no longer makes `hook::jq_fields`
  come back empty (#2120).** The helper delimits its batched fields with NUL, and a JSON string may
  legitimately encode one: a `Write`/`Edit`/`NotebookEdit` content field can. jq emitted the raw
  byte, the read split that value in two, the cardinality check saw one value too many, and the
  helper returned non-zero, which every caller treats as "skip", so the hook exited without doing
  its work. Each value is now NUL-stripped INSIDE the jq filter, so the delimiter provably cannot
  occur in a value. Stripping is not a lesser alternative to an encoding scheme, it is the only
  representable behavior: a bash variable cannot hold a NUL byte, and the per-field command
  substitution this helper replaced dropped the byte and kept the rest of the value, so content
  AFTER a NUL is returned and scanned exactly as it was before the batching. Synced from
  `lib/hook-utils.sh`.

## [0.3.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command. The
  slash-command picker then echoed that back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.2.9]

### Changed

- **Shared `hook-utils.sh`: a hook invocation spawns three fewer external processes (#1978).**
  Every hook that buffers its stdin paid an `awk` (one float division, to slice the read timeout), a
  `printf | tr -d '\r'` pipeline (a fork and an exec to delete one byte class from a string bash
  rewrites in place), and a `jq -e .` validity probe over a buffer the read loop had already parsed
  with jq. On Windows Git Bash, where process creation is `fork()` emulation, each spawn costs
  ~140 ms. Behavior is unchanged: the slice keeps the three-decimal form `read -t` is given, the
  buffer is CR-stripped as before, and the completeness verdict is reused only when jq itself
  produced it, so a host without jq still fails open exactly as it did. Also adds
  `hook::jq_fields`, which extracts several fields from one payload in a single jq process for
  hooks that read two or three of them. Synced from `lib/hook-utils.sh`.

## [0.2.8]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite, or
  autocorrect then ran on throwaway files that are not project content and carry no project config to
  opt out with; the reported case was `spelling` autocorrecting a shell variable in a scratch
  script and silently breaking it. The guard now rejects a file inside the OS temp tree when the
  project root is outside it. The exemption is deliberate and required: when the project root
  itself lives under temp, its files are still accepted. That covers a `mktemp -d` fixture checkout,
  which is how this repository's own hook suites run. Temp roots come from `TMPDIR` / `TMP` / `TEMP`
  plus the POSIX defaults, canonicalized through the same pipeline the membership comparison already
  uses. Synced from `lib/hook-utils.sh`.

## [0.2.7]

### Fixed

- **Shared `hook-utils.sh`: a wrapper's working-directory change is no longer lost when a caller
  parses only git's own global options (#1503).** `hook::git_resolve_index` walks wrapper programs
  (`env`, `sudo`, …) to reach the real `git` token, and a caller that scopes its git-global parsing
  to the slice starting at that token cannot see a relocation the wrapper already performed. GNU env
  documents `-C, --chdir=DIR` as "change working directory to DIR". The resolver now reports those
  directories in a new `HOOK_GIT_RESOLVED_WRAPPER_DIRS` result global, in execution order, so a
  caller composes them ahead of git's own globals instead of dropping them. Five spellings are read
  (`-C DIR`, `-CDIR`, `--chdir DIR`, `--chdir=DIR`, and a clustered `-vC DIR`), a repeat within one
  `env` is last-wins as env itself resolves it, and sudo's `-D`/`--chdir` is read in its unclustered
  spellings. A chdir spelled inside `-S`/`--split-string` is NOT read; that path already fails open
  for any command on `main` and is tracked in #1814. This plugin does not consume the new global; the sync keeps its copy
  byte-identical with the source. Synced from `lib/hook-utils.sh`.

## [0.2.6]

### Fixed

- **Shared `hook-utils.sh`: an in-project file spelled as a Windows 8.3 short name is no longer
  silently skipped (#1636).** `hook::physical_path` canonicalized with GNU realpath, which under
  Git Bash resolves symlinks but leaves 8.3 short names (`KYLESE~1`) unexpanded, so a short-form
  `file_path`, the shape Claude Code's own scratchpad paths take, failed the
  `CLAUDE_PROJECT_DIR` prefix comparison in `hook::read_file_path` and the hook skipped the file
  silently: no lint, no notice, no telemetry. The lib now expands short names on Windows/MSYS
  hosts (new `hook::expand_8dot3`, via `cygpath -l`) before the comparison, and only when the
  expanded form actually differs. A legitimate long name containing `~` passes through
  untouched, and a genuinely out-of-project file is still skipped: that defense-in-depth scoping
  is deliberate and preserved. 8.3 generation is a per-volume property (`fsutil 8dot3name
  query`), so the defect was live only for checkouts on a volume that generates short names,
  and invisible to contributors whose checkouts sit on one that does not. Synced from
  `lib/hook-utils.sh`.

## [0.2.5]

### Fixed

- **Shared `hook-utils.sh`: a large tool payload no longer makes this plugin's hooks silently
  skip (#1563).** `hook::buffer_stdin` read the hook payload with `read -d ''`, which consumes a
  pipe one byte at a time (~32 KB/s on Git Bash), so the `stdin_read_timeout` bound was really a
  ~64 KB throughput ceiling rather than the stall detector it was written to be. Past that ceiling
  the read returned a truncated payload and rc 1, and this plugin's hooks took their `|| exit 0`
  branch. The hook did not run at all, with no diagnostic, on exactly the large writes it was
  most wanted for. The read is now chunked (`read -N`), which bash satisfies with block reads, and
  the bound became a true idle bound: `read -t` is a deadline for the whole requested read rather
  than an inactivity timer, so a timed-out read that nevertheless returned bytes is now treated as
  progress: its partial chunk is kept and a fresh window is armed. Only a window that delivers
  nothing at all is a stall. `read -N` is Bash 4.1+, and these hooks support Bash 3.2+ (macOS
  system bash), so the pre-4.1 path falls back to the delimiter read inside the same re-arming
  loop. Measured: 50 KB drops from ~2100 ms to ~20 ms, 200 KB from ~6800 ms to ~85 ms. Synced
  from `lib/hook-utils.sh`; this plugin's own hook behavior is otherwise unchanged.

## [0.2.4]

### Changed

- **Test scaffolding: migrated `mktemp -p` temp file/dir creation to the portable `mktemp "$DIR/template"` form.** BSD/macOS `mktemp` has no `-p` flag; the directory now rides in the positional TEMPLATE argument instead, which both GNU and BSD `mktemp` accept identically. Test-only, no hook behavior change. Part of #1527 (`go-format.test.sh`).

## [0.2.3]

### Fixed

- **Shared `hook-utils.sh`: a bare or trailing unquoted `NAME=value` Bash
  command no longer leaks the assignment value into the privacy-safe
  telemetry/audit subject.** `hook::extract_bash_subject` stripped a leading
  `VAR=value` prefix only when a following command word consumed it, so a
  command whose LAST token was an unquoted assignment (e.g. `TOKEN=ghp_…`)
  survived to the subject and emitted `Bash:TOKEN=ghp_…` into
  `hook-events.jsonl` and any wired `HOOK_TELEMETRY_SINK`. A resolved token
  still shaped like a shell assignment now bails to the bare `Bash` subject,
  matching the existing quoted-value bail (`VAR=x cmd` still reduces to
  `Bash:cmd`). Synced from `lib/hook-utils.sh`; the subject is
  telemetry/audit-only, so no guard or formatter block/allow behavior changes.

## [0.2.2]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.

## [0.2.1]

### Changed

- Sync of the shared `hook-utils.sh`: the git-option parser distinguishes `--config-env`
  (an env-var name) from `-c`/`--config` (an inline value), and a `--config-env` alias for
  a guarded subcommand is refused by shape rather than by resolving the environment
  variable's value (`#740`). No behavior change for this plugin: it does not inspect git
  config values; shipped so consumers receive the shared library update.

## [0.2.0]

### Added

- **`statusMessage` declared on the hook's `hooks.json` handler** (hook-observability
  convention, `docs/conventions/hook-observability/`): a spinner label ("Formatting
  Go imports...") now shows while the hook runs. Config-only, no runtime behavior
  change.

## [0.1.1]

### Added

- Documented the generated-file guard's known limitation in
  `hooks/go-format.sh`: the leading-block scan is a deliberate string-match
  approximation of Go's own `ast.IsGenerated` (a parsed-AST classifier), the
  gap between the two is structural rather than a fixable bug, and no further
  pattern patches are planned unless a real-world generated file is observed
  defeating the scan, at which point the structural fix is a `go`-toolchain
  shell-out, not another pattern. Documentation-only; no behavior change.

## [0.1.0]

### Added

- Initial release: a `PostToolUse` hook that runs `goimports -w` on
  `Write`/`Edit` of a `.go` file, unconditionally, with no consumer-config
  opt-in gate (the one deliberate shape difference from the
  `python-format`/`spelling` pattern; see issue #832's field survey).
  Skips files carrying Go's `// Code generated ... DO NOT EDIT.` marker.
  Syntax errors goimports can't parse surface via `additionalContext` as an
  advisory finding, never a tool break. Advisory only, never blocks the
  edit.
- `hook-telemetry` conformance: emits a schema-valid envelope
  (`docs/conventions/hook-telemetry/data/go-format.schema.json`) via the
  shared `hook::emit_telemetry` helper.
- `/go-format:setup check|apply` skill for prerequisite verification.
