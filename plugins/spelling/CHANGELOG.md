# Changelog

All notable changes to the `spelling` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [5.1.15] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `.shared-files/standards/components/lefthook/lib/missing-tool.sh`, `lib/prerequisites.mjs`.

## [5.1.14] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/git-hooks/standards-check-lib.sh`.

## [5.1.13] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/su-apply-headless-toggle-never-uninstalls/prompt.md`.

## [5.1.12] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [5.1.11] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/git-hooks/resolve-tool.sh`, `lib/references/ecosystem-resolution.md`, `lib/references/plugin-reconfiguration.md`.

## [5.1.10] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- The tool configuration of the standards repository is read from origin's default branch in its clone, not from the files checked out there, also when `STANDARDS_DIR` names that clone. An unmerged branch or an uncommitted edit no longer changes what the check reports. A `STANDARDS_DIR` with no such branch, as CI downloads it, is still read as it is.

- The git-hook check library is the exact copy of the standards one (`standards-check-lib.sh` and `missing-tool.sh`). `check-lib.sh` only adds `SKIP_PLUGIN_GIT_HOOKS`, which `--resolve` runs and `CHECKS_NO_BYPASS=1` ignore. An installed hook copy reports `stale` until it is refreshed.
- A push to a remote without a default branch checks the whole branch instead of skipping it with a notice.
- The message for a missing tool says that bypassing the hook is not a fix.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

- Refresh synced `plugin-reconfiguration.md` and reference links after retiring `docs/contracts/{plugin-option-naming,retired-conventions,prerequisites,hook-telemetry}/`.

- Removed ShellCheck `disable` comments that hid no finding. Nothing a user runs changed.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- The git-hook check library reads pre-push input with CRLF line ends. The notice that a commit is not in this clone no longer appears for one that is.

- Read ecosystem records from `automation.json#conventions.ecosystems.*` ahead of legacy `docs/conventions/ecosystems/*.yaml`.

- The shared hook files are copied from the current standards commit. They only restructure the code, so behavior stays the same.

- When a tool is missing, the git hook also tells an agent what did not run, and that bypassing the hook is not a fix.

### Fixed

- The note that hooks do not run a record names an organization's record only when its `globs` match a file of the repository.

- When that clone holds the file but not on its default branch, or lacks the merged file, or Git cannot read the clone, or no copy of it can be written, one line says that the check ran without the organization configuration and gives the fix. Before, the tool's own defaults applied without a word or the unmerged file was used.

- The git hooks find the organization's tool configuration in a repository that names its standards repository only in `automation.json` (`conventions.standardsRepository`). That key now comes before `standards_repository` in `docs/conventions/source-control.yaml`, as it does for ecosystem records. An `automation.json` that holds the key and cannot be read gives one line with the fix. Reading it needs `jq` or `node`.

- Git hook setup recognizes an unedited hook copy as stale, not as locally modified, when an entry with more than eight support files gains files that are already installed. The upgrade then goes on without `--force`.

- Fix `resolve-tool.sh` fallback to repo-root `ecosystem-org-record.sh` in unassembled clones and migrate batch 1 bundle copies to `dist`-branch build assembly.

- The git hooks judge the changed lines of a file whose git attributes name a `textconv` diff driver by their real line numbers. Before, a finding on such a line could pass unseen.
- The check library keeps its two awk programs in `changed-ranges.awk` and `nul-blob-paths.awk` beside it, and a hook with a missing or empty part stops, names the folder and states a repair that also fits an installed plugin. An installed hook copy reports `stale` until it is refreshed.

## [5.1.9] - 2026-12-24

### Changed

- The `pre-commit` spelling check no longer starts several processes for each staged file to look for a generated-file marker, so a commit of many files is faster, most of all on Windows. A partly staged file is still judged by its staged copy.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The shared git-hook library offers the missing-tool message as its own function, so a hook that
  already knows a tool is missing can print it. The message and the exit status are unchanged.

- The ecosystem record that `lint.sh --resolve` and setup report may be an organization's record alone. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes. The git-hook entry still never runs a record.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [5.1.8] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [5.1.7] - 2026-12-23

### Changed

- README: removed a second, partial description of the options; the generated options reference lists every option.

## [5.1.6] - 2026-12-23

### Changed

- Skip the governing-config lookup on commits, where only `--resolve` uses its result, so the pre-commit check starts fewer processes per staged file.

## [5.1.5] - 2026-12-23

### Changed

- Git-hook installer: verify at session start starts fewer git processes in a clone with no leftover hooks. Output, options and installed files are unchanged.

## [5.1.4] - 2026-12-23

### Changed

- `setup check` reports `git_hooks_auto_refresh`, and says that the session-start notices come from `plugin-diagnostics` and appear only when it is enabled.

## [5.1.3] - 2026-12-23

### Fixed

- The README now says that the session-start notice for missing tools comes from `plugin-diagnostics`, when that plugin is enabled.

## [5.1.2] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [5.1.1] - 2026-12-21

### Changed

- Synced shared helpers (`install.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [5.1.0] - 2026-12-20

### Added

- Added machine-wide `scope=machine` git-hook installer with opt-in repo-hook chaining and uninstall restore, named `SKIP_PLUGIN_GIT_HOOKS` bypass with stderr skip report (honoring `unskippable: true`), and opt-in `git_hooks_auto_refresh` session-start stale refresh.

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

## [5.0.6] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Split shared git-hook installer into SRP modules (`common.mjs`, `manifest.mjs`, `retirement.mjs`) with no behavior change.

- Extract `detection.mjs`, `dispatcher.mjs`, and `remote.mjs` from the shared git-hook installer with no behavior change.

## [5.0.5] - 2026-12-19

### Changed

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

- Reformatted the git hook scripts with `shfmt` as bash, so a commit that stages one of them passes the shell formatting hook. Only the layout changes, and hook behavior is unchanged.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [5.0.4] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [5.0.3] - 2026-12-09

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.

## [5.0.2] - 2026-12-08

### Fixed

- The setup skill now says the typos adapter uses the standards repository's `_typos.toml` as its base config when one resolves, and the bundled default only otherwise.

## [5.0.1] - 2026-12-04

### Fixed

- The setup skill's plugin-philosophy link now points at the document's "Install subactions and refusal" section on GitHub, so it resolves in an installed copy.

## [5.0.0] - 2026-12-03

### Removed

- **Breaking:** the end-of-turn Stop row and its `spelling_end_of_turn` option are removed, so the plugin registers no Claude Code hook and starts no process when a turn ends. The git pre-commit `lint` entry runs the same check at commit. `spelling_enabled` now turns only the session-start probe on or off, and the optional `jq` prerequisite, used only by that row, is gone ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).
- The commit-time check runs only once the plugin's git `pre-commit` entry is installed in the repository: run `/spelling:setup apply install-git-hooks` there to install it.

## [4.0.7] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

## [4.0.6] - 2026-12-03

### Changed

- Git hooks start fewer processes per check: the binary-content test lists only the changed
  paths instead of the whole index or pushed tree, a check with no binary file keeps its
  changed-line list without another awk, and reading a staged file no longer pipes its index
  entry through tr.

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-batch-writes` flag for `PostToolBatch` rows); no other change to this plugin.

### Fixed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads a copy stamped over an older, shorter asset list as `stale`, not `modified`, when at most 8 of the entry's assets are installed, the stamp matches a subset of them, and each asset the stamp leaves out has an mtime no newer than the script copy. A hand edit to the script, `check-lib.sh`, a stamped asset, or a left-out asset with a newer mtime still reads `modified`. `copy` and `config-hook` judge every entry they copy before the first write, so refreshing one entry's shared `check-lib.sh` no longer makes the other entries in the same run read `modified` and get refused.

- The vendored git-hook installer's `config-hook` no longer deletes a file the same run wrote when a retired entry's script name equals a current entry's script or asset name: it deletes a retired copy only while the file still holds that retired copy or its stub.
- `config-hook` replaces a retired copy with a stub that exits 0, and reports `stubbed`, while a `hook.<plugin>-<entry>.*` git config key outside its own include still runs it, so that hook no longer fails on a missing file; it deletes the stub once no such key remains.
- A retired check whose carrying entry is installed and wired but edited or out of date is said to run through that entry, naming the copy's state, instead of not running until the entry is installed; a carrier no longer wired into its hook manager is still said not to run it. `plan`'s retired `superseded` decision carries the carrier's state as `carrierState` (`missing` for an unwired carrier).
- A lefthook job for a retired entry under a quoted hook key (`"pre-commit":`) or a dotted top-level block (`.common:`) is credited to that key instead of the hook above it.

## [4.0.5] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [4.0.4] - 2026-12-02

### Changed

- `/spelling:setup` `check inspect` and `apply install-git-hooks`: the shared install procedure now lives in `reference/git-hook-decisions.md` beside the decisions table, and the skill names only its own entries and notes.

## [4.0.3] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [4.0.2] - 2026-12-02

### Added

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads an optional `retiredEntries` list (`{ name, event, script, assets?, carriedBy? }`) from `entries.json`. `verify` reports an installed retired entry as superseded drift, naming its stamped copy, its pre-commit.d marker, its lefthook job, its husky line or its git config hook; `copy` deletes the marker and the stamped copy, or replaces the copy with a stub that exits 0 (`stubbed`) while a reported job, line or config hook still runs it, deleting the stub once that wiring is gone; it replaces an edited copy only with `--force` (`refused`). `config-hook` deletes a retired copy in its own directory, keeps an edited one until `--force`, and does so even once the plugin has no config-hook entry left. When `carriedBy` names the current entry on the same event that now runs the retired check, `verify` and `plan` say so, including when that entry is not installed or is declined. A decline of a retired entry does not carry to a current one.

## [4.0.1] - 2026-12-02

### Fixed

- The git hooks' binary-content test reads blobs in binary mode (`awk -v BINMODE=rw`), so a commit or push of a file with CRLF line endings, such as one marked `-text`, goes through on Git for Windows. Before, that build's gawk dropped the CR before each LF, the byte offsets fell short, and the hook blocked the commit or push.

## [4.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [3.4.9] - 2026-11-29

### Changed

- Shared `resolve-tool.sh` synced where this plugin carries it ([#20128](https://github.com/melodic-software/claude-code-plugins/pull/20128)): `standards_repository` is read through the new shared `rt_convention_value` helper, with the same result; no other change to this plugin.

## [3.4.8] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [3.4.7] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [3.4.6] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [3.4.5] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [3.4.4] - 2026-11-28

### Changed

- Trimmed `/spelling:setup` user-invoked frontmatter description (417 -> 147 chars) to a one-line summary without trigger phrasing.

## [3.4.3] - 2026-11-27

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_files` leaves out an exact rename (the same blob and mode under a new path), so a pure move is no longer formatted or linted as a changed file. `checks_files --include-exact-renames` keeps the full list for checks whose verdict depends on a file's name or location: the guardrails content scan and reference verify, and the spelling lint. A rename with an edit or a mode change is still listed and judged on its added lines only; a copy, an add and a modify are listed as before.
- The lint entry passes `--include-exact-renames`: typos checks file names by default, so an exact rename to a misspelled name still fails the commit.

## [3.4.2] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [3.4.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [3.4.0] - 2026-11-25

### Added

- In a repository whose `docs/conventions/source-control.yaml` names a `standards_repository`, the git-hook lint entry uses that repository's lint config from a local checkout (`STANDARDS_DIR`, else `<ghq root>/github.com/<owner>/<repo>`): typos and markdownlint-cli2 take it as the base the repository's own config merges over; ShellCheck and actionlint use it when the repository has no config of its own.

## [3.3.4] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [3.3.3] - 2026-11-24

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_changed_lines` and `checks_added_ranges` take an opt-in `--skip-reindent`, which leaves out an added line equal, leading and trailing whitespace aside, to a line the same file's diff removes (a reindent, or a move within the file). Without it, every added line still counts, so this plugin's checks judge the same lines as before.

## [3.3.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [3.3.1] - 2026-11-24

### Changed

- `/spelling:setup` now carries a `## Related` section that points at `/toolchain:lint` and
  `/toolchain:setup`.

## [3.3.0] - 2026-11-23

### Added

- the `lint` entry skips generated files

  A file whose first 5 lines match `@generated`, `<auto-generated` or Go's
  `// Code generated ... DO NOT EDIT.` line is not passed to typos, judged on
  the staged copy at commit time and the work tree at turn end. The multi-valued
  git config key `spelling.generatedHeader` adds markers without a tracked file.
  `--resolve` reports a skipped file as not governed, naming the marker, and the
  refusal message names the key.

## [3.2.3] - 2026-11-22

### Changed

- Setup names `docs/conventions/ecosystems/<ecosystem>.yaml` as the record it drafts commands for, in place of `.claude/ecosystems/`. The hook library's record note also finds a record at `docs/conventions/ecosystems/`; hooks still never run a record's command. The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [3.2.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [3.2.1] - 2026-11-21

### Changed

- **The vendored git-hook installer renders a format and lint pair as one piped lefthook group.** `lib/git-hooks/install.mjs` and the setup skill's `git-hook-decisions.md` now return a plugin's pre-commit `format` and `lint` entries as one `lefthook-config` decision, carrying `entries`, so lint runs after format even under `parallel: true`. This plugin's own entries render as before ([#16911](https://github.com/melodic-software/claude-code-plugins/issues/16911)).

## [3.2.0] - 2026-11-20

### Changed

- The git-hooks remote plan names the git URL of the marketplace the plugin was installed from (its GitHub or git source), so a fork's install fetches the fork; the publisher URL in `entries.json` stays the default when the marketplace has no such source.

## [3.1.6] - 2026-11-19

### Changed

- When the inherited `GIT_CONFIG_COUNT` is not a number, the end-of-turn check still runs no git and passes, and now prints one stderr line saying why.

## [3.1.5] - 2026-11-18

### Security

- The end-of-turn hook runs its git-hook entry (`--worktree`) with `core.fsmonitor=false` and `core.hooksPath=/dev/null` in the child's environment (`hook::git_untrusted_env`, through `GIT_CONFIG_COUNT`), so the entry's git calls no longer start a `core.fsmonitor` command or git hook named in the repository's config.

## [3.1.4] - 2026-11-18

### Changed

- The shared `resolve-tool.sh` adds `rt_git`, the git that format and lint adapters run: `hook::git_untrusted` inside a Claude Code hook, plain git otherwise. This plugin's adapters do not call it yet.

## [3.1.3] - 2026-11-18

### Changed

- `setup` `check` gives the reason it opens plugin files by path and never runs Glob or Grep over the plugin directory: a search passed the installed plugin's deeply nested cache path can fail to start on some hosts because the path is too long ([#16871](https://github.com/melodic-software/claude-code-plugins/issues/16871)).

## [3.1.2] - 2026-11-18

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [3.1.1] - 2026-11-18

### Security

- The shared hook::file_is_gitignored check runs git with core.fsmonitor and core.hooksPath turned off on the command line, through the new hook::git_untrusted helper, so a repository whose config names a command cannot make it run.

## [3.1.0] - 2026-11-18

### Added

- The git-hook entries ship as a lefthook remote (`git-hooks/lefthook-remote.yml`), and
  `apply install-git-hooks scope=shared` prefers it: one `remotes:` entry naming the
  marketplace's root `lefthook-remote.yml` runs them from main, with nothing copied.
- The session-start drift check counts an entry installed through that remote as `ok`.
- A failing remote job prints the per-clone `lefthook-local.yml` skip for that job.
- A remote plan naming the root `lefthook-remote.yml` lists the plugins it turns on and reports
  a missing tool, decline or migration for each of their entries, and `verify` prints a
  `tool` line for each of their entries whose tool is missing.

## [3.0.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [3.0.0] - 2026-11-17

### Changed

- The git-hook entry and the opt-in end-of-turn check run typos through the shared format and lint runner, as the plugin's typos adapter (`git-hooks/adapters.sh`). It runs with or without a repository typos config, as before. The hooks never run a command from the repository's spelling record (`.claude/ecosystems/spelling.yaml`); `/toolchain:lint` and `/toolchain:check` run its `lint-cmd` on request, and `setup check` says when a record exists. File names reach typos as arguments.
- typos exiting non-zero with no `<path>:<line>` finding fails the commit closed and shows its output.
- `setup check` reports the lint concern from the entry's `--resolve` row (with paths, one row per file, naming the typos config that governs it, or saying none does). `setup apply` drafts a `lint-cmd` for `/toolchain:setup apply spelling` when the repository uses a spell-checker the plugin ships no adapter for, and never writes the record.

### Removed

- The `typos-check` git-hook entry is retired for `lint`, which reports typos on added lines and rewrites nothing. Installed copies, lefthook jobs and the `checks.spelling.typos-check.declined` key change; `setup check` reports an installed `typos-check` copy as superseded, `apply install-git-hooks` retires it, and a decline of `typos-check` carries to `lint`.

## [2.2.0] - 2026-11-17

### Added

- Carries the shared format and lint runner (`lib/git-hooks/resolve-tool.sh`), which picks the plugin's shipped adapter for a file its tool's own config opts in and runs it with file names as arguments; it never runs an ecosystem record's command. No hook of this plugin uses it yet.

- The git-hook installer reads two new `entries.json` fields. `earlierEntries` (`[{"from": <old entry>, "to": [<entries>]}]`) reports what an install of a split or renamed entry left as superseded drift, and carries a decline of the old entry to every entry it became. `resolved: true` on an entry takes its tools from the entry script's `--resolve` rows, which run nothing, so a missing-tool decision names only an adapter tool the repository's own config opts in to. A top-level `ecosystems` list names the ecosystem records the plugin's setup reports.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- Carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`): `/toolchain:setup apply <ecosystem>` is the one writer of an ecosystem record's `fix-cmd` and `lint-cmd`, and a format or lint plugin's setup drafts them for it.

## [2.1.0] - 2026-11-16

### Added

- `setup check inspect` lists what runs at each git hook stage in the repository, under whichever hook manager it uses (plain hooks, husky, Husky.Net, lefthook, git config hooks, or a hook no manager owns), and times this plugin's own entries that change no files, from installed copies that still match what the plugin ships, on the staged set, a message file or the branch against its upstream. Every other hook, an edited, forged or older copy, and a git config hook the repository disables is listed as not run, with the reason; a script path outside the work tree and the hooks directory is never followed. The installer's new `inspect` action is read-only.
- The git-hook installer detects Husky.Net (`.husky/task-runner.json`) as husky with `variant: "husky.net"`, so it installs as husky does, and `inspect` lists the Husky.Net tasks a `husky run --group` or `--name` line selects.
- Setup's `husky-config` decision says how to create a new `.husky/<event>` under Husky.Net: with `#!/bin/sh`, executable and staged at mode 100755, since git runs that file directly there and skips one that is not executable.

## [2.0.13] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

## [2.0.12] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

- The setup skill's heading for what it leaves undone drops capital-letter emphasis.

## [2.0.11] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [2.0.10] - 2026-11-14

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: the changed-line ranges no longer read an added line starting `++ b/` as a file header, so findings in the hunks after it stay with their real file.

## [2.0.9] - 2026-11-14

### Changed

- Shared `check-lib.sh` synced where this plugin carries it: it gains `checks_restage`, which the typos entry does not call.

## [2.0.8] - 2026-11-14

### Fixed

- The pre-commit and pre-push checks now test the changed files for binary content with a fixed number of processes instead of three per file. Each check reads the index, or each pushed tip, through one listing and one `git cat-file --batch`, and reads work tree files with no extra process. On Windows, a commit that staged a few hundred files spent minutes starting git once per file. A file still counts as binary only when its first 8,000 bytes hold a NUL byte, whatever its attributes say. Installed hooks report drift until reinstalled.

## [2.0.7] - 2026-11-14

### Fixed

- A merge commit no longer formats or lints the files the merge takes unchanged from another parent: the pre-commit file list skips a path whose staged entry equals a merge head's. Installed hooks report drift until reinstalled. A merge the old hook already formatted keeps those files listed; restore them from the merge head or redo the merge.

## [2.0.6] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [2.0.5] - 2026-11-14

### Fixed

- **The typos-check pre-commit entry no longer fails on a commit of several hundred staged paths with "Argument list too long" ([#15982](https://github.com/melodic-software/claude-code-plugins/issues/15982)).** The staged paths now reach typos on stdin (`typos --file-list -`), so no count or length of them reaches the command line, which Windows caps at 32,767 characters. A path holding a line feed or carriage return is still checked, through its own command-line call, and a list typos cannot decode is retried once on the command line. The entry now needs typos 1.16.19 or later, the first release with `--file-list`. Rerun `/spelling:setup apply install-git-hooks` to refresh an installed copy; `/spelling:setup check` reports drift until then.

## [2.0.4] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

## [2.0.3] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.3.2] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [2.0.2] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

- Corrected in place: the released entries [0.7.5], [0.6.39] now name the JavaScript formatting plugin `javascript-format`, its current name.

## [2.0.1] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.1.0] now name the Python formatting plugin `python-format`, its current name.

## [2.0.0] - 2026-11-12

### Changed

- The plugin is now `spelling`: install it as `spelling@<marketplace>`, and its setup skill runs as `/spelling:setup`.
- The options are `spelling_enabled` and `spelling_end_of_turn`, with kill-switch variables `CLAUDE_PLUGIN_OPTION_SPELLING_ENABLED` and `CLAUDE_PLUGIN_OPTION_SPELLING_END_OF_TURN`. Saved values move to the new keys through the dotfiles rename map on the next converge; a machine not managed by that dotfiles repository sets them again.
- The git pre-commit entry installs under `.githooks/spelling/`, its decline key is `checks.spelling.typos-check.declined`, and its findings start with `spelling:`. In a repository that had the entry, `/spelling:setup check` reports what the earlier install left as `superseded`, and `/spelling:setup apply install-git-hooks` installs the entry, removes those artifacts on your yes and keeps an earlier decline under the new key.

- Corrected in place: the released entries [0.12.11], [0.11.5], [0.10.0], [0.9.8], [0.9.0], [0.8.11], [0.8.6], [0.8.5], [0.8.0], [0.7.6], [0.7.5], [0.7.1], [0.7.0], [0.6.62], [0.6.60], [0.6.59], [0.6.57], [0.6.43], [0.6.42], [0.6.32], [0.6.28], [0.6.16], [0.6.4], [0.5.3], [0.5.2], [0.5.0], [0.4.4], [0.4.0], [0.3.4], [0.1.0] now name the spell-check plugin `spelling`, its current name.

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
- `setup`'s "does NOT do" list now names the read-only version probes and the installer commands `check` and `apply` run, instead of claiming no tool runs.
- `setup`'s Node.js step points at the setup page's npm section instead of restating it.

No behavior change.

## [1.0.12] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.11] - 2026-11-09

### Changed

- Shared `check-lib.sh` synced where this plugin carries it ([#14868](https://github.com/melodic-software/claude-code-plugins/pull/14868)); no other change to this plugin.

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

- `setup check` tells the model to read option values from the rendered skill text and never put a `${user_config.*}` string in a shell command.
- `setup check` names `prerequisites.json` and the bundled config by their paths under the plugin root, so the model reads it instead of searching the plugin directory.
- `setup check` opens plugin files by the paths it names and never searches the plugin directory.

## [1.0.4] - 2026-11-04

### Fixed

- `setup check` no longer offers to create a typos config; it reports the config as INFO and says the user can add one.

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

## [1.0.1] - 2026-11-03

### Changed

- The README's requirements no longer list the package managers that install typos; they keep the rule that the machine's owner puts typos on `PATH` and that it is never downloaded, and link typos' Install section with an as-of date and a recheck trigger.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`.

## [0.13.3] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.13.2] - 2026-11-02

### Fixed

- On a merge commit, the pre-commit check now reports findings only on the lines that the merge's
  conflict resolution adds. A finding on a line the merged branch already holds no longer blocks the
  merge. Outside a merge, the check still reports findings on every line the commit adds.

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

## [0.13.1] - 2026-11-02

### Fixed

- **A shared git-hook install stages every copy that starts with a shebang as `100755`.**
  `install.mjs copy --scope shared` staged the check lib and shebang assets at `100644` and wrote
  them `0644` on disk, which a consumer's hygiene check rejects. Copies with a shebang are now
  executable on disk and in the index, every other copy is `100644`, and a rerun repairs a copy
  whose exec bit is wrong
  ([#9426](https://github.com/melodic-software/claude-code-plugins/issues/9426)).

## [0.13.0] - 2026-11-02

### Changed

- The `SessionStart` probe and node-notice rows are gone (#6633): `prerequisites.json` declares `session_probe`, and harness-ops' one `SessionStart` runner starts this plugin's probe, so a missing tool or a drifted git-hook entry is still reported at session start while harness-ops is enabled. A missing `node` is reported by harness-ops' row.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.12.12] - 2026-11-01

### Fixed

- The git hook check now fails, naming the tool and saying the change was not fully checked, when git or awk fails while it lists the changed lines or filters findings to them. A crashed awk run used to leave every finding filtered out and the hook passing.
- A push over a remote commit this clone has not fetched is checked from its merge-base with the default branch, with a notice saying to fetch, instead of failing on the missing object.

## [0.12.11] - 2026-10-30

### Changed

- `/spelling:setup`: the reconfiguration guidance names `claude plugin configure spelling@<marketplace> --values-stdin` as the preferred headless route and keeps the `claude plugin install --config` rerun as its fallback for a Claude Code release before 2.1.285, with each route's scope rule and failure signal, per the plugin-reconfiguration convention.

## [0.12.10] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.12.9] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.12.8] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.12.7] - 2026-10-30

### Changed

- Shared `install.mjs` synced where this plugin carries it: the vendored git-hook installer gains
  a `config-hook` action for `commit-msg` entries, which this plugin has none of; its own entries
  install and verify as before
  ([#9775](https://github.com/melodic-software/claude-code-plugins/issues/9775)).

## [0.12.6] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.12.5] - 2026-10-28

### Changed

- The `remotes:` entry `install.mjs plan --scope remote` writes into a consumer's `lefthook.yml` now sets `refetch_frequency: 1h` instead of `24h`, so a hook fix merged to `main` reaches each clone's commits and pushes within an hour. A consumer that already committed the entry keeps `24h` until it edits the line.

## [0.12.4] - 2026-10-28

### Fixed

- A git-hook entry installed before its manifest listed an asset now reads `stale` rather than `modified` in `verify` and `plan`, so `copy` refreshes it and adds the asset without `--force`. Deleting an asset the install's stamp covers still reads `modified`.

## [0.12.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.12.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.12.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.12.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.11.8] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.11.7] - 2026-10-26

### Added

- The git-hook installer's shared plan (`lib/git-hooks/install.mjs plan --scope shared`, plain hooks, `core.hooksPath` not yet `.githooks`) returns a `shared-entries` decision before `hooks-path`, listing what setting `core.hooksPath` would also run that this plugin did not install: `<event>.d/` markers other than its own, any `.githooks/*.pre-checks` hook, any other hook file there that is not the dispatcher, and every tracked file under `.githooks/local/` ([#7613](https://github.com/melodic-software/claude-code-plugins/issues/7613)). Setup shows the list and sets `core.hooksPath` only on the user's yes. With none present the plan is unchanged.

## [0.11.6] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.11.5] - 2026-10-25

### Fixed

- **Git hook entry:** `typos-check.sh` starts under `sh` and starts no `bash` by name, which on Windows can be System32's WSL launcher. The vendored check lib reruns it under the first bash on `PATH` outside System32; with none, bash is a missing tool under the check-placement contract (`checks.skipmissing`, else fail for an agent and a notice for a person). The vendored installer's plain dispatcher runs an entry that starts `#!/bin/sh` with `sh` (an older copy by its own first line until it is refreshed), its lefthook and husky run lines read `sh <path>`, and it replaces a dispatcher an earlier release wrote instead of refusing it as modified. Rerun `/spelling:setup apply install-git-hooks` to pick it up ([#9774](https://github.com/melodic-software/claude-code-plugins/issues/9774)).

## [0.11.4] - 2026-10-24

### Changed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) accepts an optional `remote` block in `git-hooks/entries.json` and a `plan --scope remote` that returns a lefthook `remotes:` entry for it; a plugin without the block behaves as before, and `copy --scope remote` is a usage error.

## [0.11.3] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [0.11.2] - 2026-10-20

### Added

- The bundled git-hook check library's `checks_file_text` takes `--tip` and, in pre-push mode, reads a path from the tip of the pushed range that changed it; the new `checks_regular_file` reports whether the path is a regular file in the same place.

### Fixed

- The shared git-hook check library reads the range diff with `--text`, so a tracked `-diff` attribute no longer hides a text file's added lines from a check, and drops a file whose content holds a NUL byte in its first 8000 bytes, so binary content never reaches a check as changed lines.

## [0.11.1] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.11.0] - 2026-10-18

### Added

- Git-hook drift notices honor a decline key at any git config scope: `decline --global` declines an entry in every clone, `checks.git-hooks.declined` set true declines every entry of every plugin, and an entry's own key set to `false` in a clone opts it back in.

### Changed

- Setup links the marketplace adoption guide for what each install scope means to the user.

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.10.2] - 2026-10-16

### Fixed

- The pre-push range reader treats an all-zero object id of any width as zero, so in a SHA-256 repository a new branch is checked from its merge-base and a deletion is skipped instead of the hook checking nothing.

## [0.10.1] - 2026-10-16

### Changed

- Shared `check-lib.sh` synced where this plugin carries it: it gains `checks_refuse_config_drift`, which the typos entry does not call.
- Test-only: drops an unused test helper copy and stops a test case restating the plugin hint wording.

## [0.10.0] - 2026-10-16

### Added

- A git pre-commit entry, `typos-check`, that blocks a commit only on a typo in a line the commit adds, with the bundled `config/default-typos.toml` copied beside it. `/spelling:setup apply install-git-hooks [scope=local|shared]` registers it with lefthook, husky or plain git hooks, and `check` reports its drift.
- The opt-in `spelling_end_of_turn` option: when a turn ends, the same check runs over the uncommitted changes and hands its findings back, at most once per turn.
- The SessionStart probe reports a missing, stale or edited git-hook entry once per session.

### Removed

- The per-edit PostToolUse spell-check row: findings now arrive at commit time from the pre-commit entry, or at turn end with `spelling_end_of_turn` on. Its write mode, the write-in-place and lint-gitignored options, and the SessionStart `compact|clear` row that re-sent its findings went with it.
- jq as a requirement: no remaining row needs it, so a host without jq no longer gets a notice at session start.

## [0.9.14] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- Replace restated Claude Code docs text with pointer records (exact section anchor, as-of date, recheck trigger) in the check skill, the README and hook comments.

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

## [0.9.13] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.9.12] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.9.11] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.9.10] - 2026-10-07

### Changed

- **Test suite only; nothing shipped changes.** The hook test's PATH probe forces native symlinks, so under Git Bash a link fails instead of copying a PATH directory into the temp dir.

## [0.9.9] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.9.8] - 2026-10-04

### Changed

- **Hook text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** A report-only run reads `spelling: <file> has N typo(s):` with no "report-only, NOT modified" status line; a write-mode run on a denied path adds why it was not rewritten in the heading. The residual heading loses "(advisory)". The allow-list pointer is one line, once per file, on each channel. An unchanged typo set on a re-edit sends nothing; it is sent again after a clean run, or after compaction or `/clear`, which a new `SessionStart` `compact|clear` row handles. A typos break reads `spelling: typos failed on <file>:` and is sent once per distinct output. The missing-typos notice is composed from `prerequisites.json`, with the install route on the user's copy only, and no longer says it renews every eighth skip; its `degrade` text drops "edits still go through".

## [0.9.7] - 2026-10-04

### Changed

- The SessionStart node-notice and formatter probe rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.9.6] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.9.5] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing hook tool goes to the user only, and names where the hook looks for it; the model hears of it at the hook's first skip. The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [0.9.4] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.9.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.9.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.9.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.9.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names the plugin's `check` skill and is silenced by the plugin's kill switch. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.
- Hooks call `hook::require jq` where they called `hook::require_jq`.

## [0.8.16] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.8.15] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list, with a `degrade` line per entry ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.
- The `SessionStart` row runs `lib/prerequisites.mjs probe` behind the same `--run-if-unset-or-true` kill-switch gate, and `hooks/probe-prerequisite.sh` is deleted. The notice text, its once-per-session latch shared with the per-edit hook, and its silence when the kill switch is off are unchanged; the hook test suite asserts each.

## [0.8.14] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.8.13] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.8.12] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.8.11] - 2026-10-02

### Changed

- Option titles follow the plugin-option-naming convention
  (`docs/conventions/plugin-option-naming/`): `spelling_enabled` is titled `Spell-check on edit`
  and the write-in-place option is titled `In-place spelling corrections`. No key, type or
  default changed.

## [0.8.10] - 2026-10-02

### Changed

- **The README's hook-behavior notes state our decisions and point at the docs.** The timeout tail,
  the omitted `MultiEdit` matcher, the Git Bash requirement on native Windows, the `node`
  requirement and the decision to keep the row synchronous are each a decision with a pointer to the
  anchored docs section, an as-of date and a recheck trigger, and none of the page's wording is
  stored. No hook behavior changes.
- The README points at typos' own config-file search instead of listing the file names.

## [0.8.9] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.8.8] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.8.7] - 2026-10-01

### Changed

- Shared `hooks/hook-utils.sh` resynced from the repository library, and the hook test's missing-`jq` comment now says the notice is once per session and agent (comment wording only, no behavior change).

## [0.8.6] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks run it, so `/claude-ops:prerequisites` now reports a missing `node` and names the plugin's `check` skill, which probes it.

## [0.8.5] - 2026-10-01

### Changed

- **`prerequisites.json` declares `jq`.** The hook skips without it, so `/claude-ops:prerequisites` and the SessionStart probe now report a missing `jq` and name the plugin's `check` skill, which probes it.

- **The SessionStart probe reports every missing tool in one hook document.** With `jq` declared beside the formatter, a host missing both used to print two JSON documents, which Claude Code cannot read as one hook result.

## [0.8.4] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.8.3] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.8.2] - 2026-09-30

### Changed

- Test-only: the hook suites assert the telemetry envelope through the schema-driven `check_envelope` in the shared test helper `hooks/hook-test-sink.sh` instead of a transcribed field list. No behavior change.

## [0.8.1] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change. `rewrite-guard.sh` is no longer carried.

## [0.8.0] - 2026-09-29

### Added

- The manifest declares its prerequisites, a SessionStart probe prints a notice when one is missing, and the plugin's `check` skill reports whether the binary resolves without installing.

### Changed

- The SessionStart probe uses the same latch key as the PostToolUse missing-`typos` notice (`spelling-typos`), so the probe's notice counts as the first and the first PostToolUse notice stays silent until the renewal. The notice also names the plugin's `check` skill.

## [0.7.9] - 2026-09-29

### Changed

- The setup skill's install refusal cites the shared refusal reasons in `docs/plugin-philosophy.md` instead of a plugin-specific rationale.

## [0.7.8] - 2026-09-29

### Changed

- Test-only: the hook suites use the shared telemetry-sink test helper `hooks/hook-test-sink.sh` instead of an inline copy. No behavior change.

## [0.7.7] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.7.6] - 2026-09-29

### Changed

- **The missing-`typos` notice uses the `prerequisite` notice class ([#4240](https://github.com/melodic-software/claude-code-plugins/issues/4240)).** It latches once per session, shared by every agent, instead of once per session and agent, and the renewal on every eighth skip keeps the install route. The notice text says so. The missing-`jq` notice keeps its per-session-and-agent latch.
- **The gitignore check runs after the typos binary is resolved ([#4671](https://github.com/melodic-software/claude-code-plugins/issues/4671)).** The `git check-ignore` spawn is paid only when typos is about to run. On a host without `typos`, an edit to a gitignored file now emits the once-per-session missing-`typos` notice instead of skipping silently first. The lint-gitignored option's default and its meaning are unchanged.
- **The setup skill records its basis for the policy-disabled row and for step 1's limit ([#4566](https://github.com/melodic-software/claude-code-plugins/pull/4566)).** Both carry a dated four-part record against the skills docs. Step 1 says why it only reports a Bash version: on Windows without Git Bash the `shell: bash` skill fails to load, and the README Requirements now say to install Git for Windows and rerun. The skill's notice wording matches the hook's latch scopes, and a new eval covers the Windows case.
- CHANGELOG: corrected the 0.7.5 entry, which claimed a session-start probe and `prerequisites.json` this plugin does not ship. The probe and manifest for the remaining binary-probing format plugins are tracked in [#5286](https://github.com/melodic-software/claude-code-plugins/issues/5286).

### Documentation

- README Requirements and the setup skill's `check` now list Node.js, which every hook launch needs since 0.7.1: without `node` the hook does not launch and spelling is not checked ([#3708](https://github.com/melodic-software/claude-code-plugins/issues/3708)). The check runs `node --version`, not `command -v node`, so a broken version-manager shim fails it.
- README hook cost accounting: a disabled hook costs a `node` process and an enabled edit costs `node` plus bash, not one shell and an unchanged count. Dropped the pre-0.7.1 disabled-row figures and added 2026-09-29 Linux rows for 0.7.6, marking the 0.6.35 and 0.6.55 figures and the 0.6.48 census as predating the launcher.
- README: removed the unreproducible 2026-09-27 Linux spawn-equivalent table and the stale nine-plugin count.
- CHANGELOG: restored the `### Changed` headings on 0.6.65 and 0.6.64.

## [0.7.5] - 2026-09-28

### Changed

- **The shared `hooks/hook-utils.sh` gained the optional `prerequisite` notice class ([#4240](https://github.com/melodic-software/claude-code-plugins/issues/4240)).** A `prerequisite` notice latches once per session and keeps its install route on renewal. `spelling` adopts it for the missing-`typos` notice only, in the next release. It ships no session-start probe, no `prerequisites.json` and no model-invocable check: its hook fires on every Write, Edit and NotebookEdit of any file, so the missing-binary branch is reached on the first edit. `javascript-format` and `go-format` are gated by config or extension, and were the silent ones in #4240.

## [0.7.4] - 2026-09-28

### Changed

- README: a missing-tool skip says it fires once per session and agent, renewed every eighth skip, to both Claude and the user ([#4612](https://github.com/melodic-software/claude-code-plugins/issues/4612)).

## [0.7.3] - 2026-09-28

### Fixed

- hook-utils.sh: `hook::repo_relative_path_to` trims a trailing separator and, on Windows, compares the prefix case-insensitively, then falls back to the caller's own spelling when `cygpath` sends the two sides to different trees. Telemetry `data.file` stays `src/run.sh` instead of the basename ([#4527](https://github.com/melodic-software/claude-code-plugins/issues/4527)).

## [0.7.2] - 2026-09-28

### Changed

- README: what `guardrails`' `block-hook-bypass` covers of the unseen write paths now includes `python3 -c` writes that use a file-write call it recognizes, and names `perl -i`, `tee`, a standalone `cp`, and `node -e` among the forms it does not detect.

## [0.7.1] - 2026-09-28

### Changed

- The spelling row is exec form. `hooks/exec-bash.mjs --run-if-unset-or-true SPELLING_ENABLED` exits 0 before bash when the option is set to something other than `true` ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)).

## [0.7.0] - 2026-09-28

### Changed

- **A file the repository gitignores is left alone by default** ([#4671](https://github.com/melodic-software/claude-code-plugins/issues/4671)). An edit to a gitignored path, such as a `.work/` scratch file, is now neither reported nor rewritten in write mode. Set the lint-gitignored option to `true` to act on gitignored files again. The check is `hook::gitignored_out_of_scope` in the shared `rewrite-guard.sh`.

## [0.6.70] - 2026-09-28

### Changed

- hook-utils.sh: `hook::shell_c_operand` reads a `wsl` / `wsl.exe` command word as a child shell. It hands back the command line wsl runs inside the Linux distribution (`hook::wsl_operand`), read the way wsl's own `WslClient.cpp` reads it: for the default shell, the remaining words rebuilt with the MSVCRT quoting Git Bash uses for a Windows command line; after `-e`, `--exec` or `--shell-type none`, re-quoted argv. A leading distro GUID and `~` are stripped, and wsl's `-d`, `-u`, `--cd`, `--distribution-id`, `--shell-type` and `--parent-console` operands are stepped over. A hook that re-parses a `sh -c` operand now reads past a `wsl` prefix too ([#4242](https://github.com/melodic-software/claude-code-plugins/issues/4242)).

## [0.6.69] - 2026-09-28

### Documentation

- README "Why the row stays synchronous" records the decision not to run the report-only row with `async: true` ([#4677](https://github.com/melodic-software/claude-code-plugins/issues/4677)). The hooks reference (re-fetched 2026-09-28) delivers an async hook's output on the next conversation turn, not alongside the tool result, and in an idle session only after the next user message. It kills a still-running async hook at `claude -p` teardown, enforces no `timeout` on one, and shows neither of its fields to the user. Report-only findings already use `additionalContext` alone, so the user-visible loss would be the once-per-session missing-`typos` notice, and the agent would get the last edit's finding after it had moved on. Kept synchronous at 472 to 649 ms per edit on Windows and about 30 ms on Linux. No behavior change.

## [0.6.67] - 2026-09-27

### Changed

- hook-utils.sh: `hook::bash_parse_segments` splits a command in time linear in its length. It took one `${cmd:i:1}` per character, and bash measures the whole string on each of those, so a parse was quadratic: 1.27 s for a 10,000-character heredoc under en_US.UTF-8 against 84 ms now. The command is split in 4096- and 64-byte blocks under the C locale, and the caller's `LC_ALL` is put back afterwards. Every segment it reports is byte-identical to before under en_US.UTF-8, C.UTF-8 and C. The parse is also reachable as `hook::bash_parse_segments_uncached`, for a dispatcher that shares one parse across the hooks of an event ([#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528)).

## [0.6.66] - 2026-09-27

### Changed

- README: the hook budget no longer publishes 26.0 spawn-equivalents (0.6.35) as the current figure. It adds the 2026-09-19 audit's 18.7 on 0.6.55 for the Windows host and a 2026-09-27 same-method Linux comparison showing 0.6.62 about 30 percent below 0.6.35.

## [0.6.65] - 2026-09-27

### Changed

- **`setup` probes `jq` and `typos` at load time.** The two `command -v` checks run as pre-computed
  context, so `check` reads the result instead of making two Bash calls. The FAIL rules are
  unchanged, a policy-disabled injection falls back to the Bash probe, and any post-remediation
  re-check still probes live.

## [0.6.64] - 2026-09-27

### Changed

- README: documents that a gitignored path is still scanned, because the hook names the file explicitly and `--force-exclude` covers only typos' own excludes; `[files] extend-exclude` is the lever.
- README: documents the write paths the `Write|Edit|NotebookEdit` matcher never sees (Bash heredoc, redirect and `sed -i`, PowerShell, MCP filesystem tools), what `guardrails`' `block-hook-bypass` covers of them, and why `MultiEdit` is not in the matcher.
- README: documents the write-mode timeout tail. The second typos pass rewrites the file before the hook discloses it, so a cancel at the 15-second `timeout` between the two leaves a rewrite undisclosed.

## [0.6.63] - 2026-09-27

### Changed

- Setup's reconfigure recipe states the measured reason to pass the scope `claude plugin list` reports: a rerun at another scope adds an install record there and enables the plugin at that scope (measured in both directions), while the value itself always lands in user settings. It no longer says the write lands at a scope that does not load. It also says a rejected `--config` value prints a warning yet exits 0, so read the output ([plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/plugin-reconfiguration/README.md)).

## [0.6.62] - 2026-09-25

### Changed

- spelling.sh: in report-only mode the finding classifier is built with bash builtins instead of a jq process when every line of typos' output is a finding in its own field order with printable-ASCII text and no quote or backslash, and the output is at most 16 KB. Byte-identical to the jq program's output; anything else, write mode, and every Windows bash still run jq.
- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.
- spelling.sh: the finding classifier returns its counts and arrays through `tostring`, so every field it returns is a string and `hook::jq_fields` reads them with the builtin parser instead of a second jq process. Same values.

## [0.6.61] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.6.60] - 2026-09-24

### Fixed

- `hooks/spelling.test.sh`: `run_hook_env` feeds the hook its payload through a here-string instead of a pipe. On the kill-switch case the hook exits before reading stdin. A `printf` still writing then failed on the closed pipe, and `pipefail` failed the case intermittently (#4458). Test only; nothing the plugin ships changes.

## [0.6.59] - 2026-09-24

### Changed

- The opt-in hook row runs `exec bash` on `hooks/spelling.sh` instead of executing the script,
  so an enabled fire no longer execs `/usr/bin/env` (the `#!/usr/bin/env bash` shebang) before bash.
  Hook behavior is unchanged (#4442).

## [0.6.58] - 2026-09-23

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.6.57] - 2026-09-23

### Changed

- The `hooks/hooks.json` row reads `spelling_enabled` in the shell Claude Code runs it
  in and execs `hooks/spelling.sh` only when the switch is on, so a disabled hook no
  longer starts the script's `env` and bash. The option is spelled brace-free
  (`$CLAUDE_PLUGIN_OPTION_SPELLING_ENABLED`), so the shell reads it from the
  environment at run time and the value is never spliced into the command text, and the
  row pins `"shell": "bash"` because the hooks reference says the shell "Defaults to
  `bash`, or to `powershell` on Windows when Git Bash isn't installed"
  (https://code.claude.com/docs/en/hooks, the `shell` field, verified 2026-09-23). The
  row runs `set +u` first, so an inherited nounset (`SHELLOPTS`, `BASH_ENV`) cannot turn
  an unset option into a failed row. Measured on a Windows Git Bash host, 15 interleaved
  trials with the switch off: 96.1 ms for the old row, 23.7 ms for the new one, against a
  24.0 ms `bash -c :` floor (medians). The script keeps its own switch for direct invocation, and
  the scan-everything behavior (#3411) is unchanged.

## [0.6.56] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.6.55]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.6.54]

### Changed

- The formatter and lint hook suites fold run_hook onto run_hook_env, drop a dead tool-probe guard line, and extract their repeated jq context reads and trace counts into small helpers; the statusline suites share one run_env; stale narration is trimmed from four hook comments. Every suite's output is byte-identical apart from timings, and the context-zone twins stay identical.

## [0.6.53]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.6.52]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.6.51]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.
- **The plugin's prose drops its em dashes.** This changelog and `skills/setup/SKILL.md` were rewritten. Wording only, with no change to any hook, flag, or default. No heading was touched, so every release still parses. The setup body's two reconfiguration lines converged byte-for-byte on the wording its sibling plugins already carry. The released sections corrected in place are 0.6.41, 0.6.26, 0.6.25, 0.6.23, 0.6.21, 0.6.16, 0.6.13, 0.6.6, 0.6.4, 0.6.3, 0.6.2, 0.6.1, 0.6.0, 0.5.3, 0.5.2, 0.5.1, 0.5.0, 0.4.4, 0.4.3, 0.4.2, 0.4.1, 0.4.0, 0.3.4, 0.3.2, 0.3.1, 0.3.0, 0.2.0, and 0.1.0: their wording changed, their facts did not.
- **Two entries say what a case carries instead of calling it load-bearing.** They now read "the one case where it matters" and "deliberate and required".
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md` and every `skills/*/SKILL.md`.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.

## [0.6.50]

### Changed

- **The hook's exit arms go through the shared `hook::finish`**, which takes
  the rewrite guard's disclosure, emits telemetry with the arm's verdict,
  emits exactly one channels document and exits, instead of each arm spelling
  that sequence itself.
- **Emitting accumulated context no longer forks `jq`.** The accumulator's
  flush now composes through the fork-free emitter that builds the same
  document, which removes two processes from a run that emits context twice.

This hook stays outside the shared formatter engine on purpose: it derives its
disclosure from the tool's own report rather than from an exit-code map.

## [0.6.49]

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

## [0.6.48]

### Changed

- **The README records why the manifest carries no `if` row (#3411).** The
  sibling formatters filter by extension at the manifest; the read-only scan
  here is language-agnostic, so the set a declarative file-type filter would
  reproduce is every file and a narrower row would silently stop scanning
  whatever it left out. The write-mode allowlist never gates the scan, and
  `NotebookEdit` stays in the matcher. The section also records the kernel
  census on a clean `.md` Write. Documentation only; no hook behavior
  changes.

## [0.6.47]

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
- **The always-on Write/Edit/NotebookEdit hook drops leftover basename, pwd,
  and helper-capture forks.** `FILE_BASE` is `${FILE##*/}` (and a backslash
  trim); `repo_root_to` / `repo_relative_path_to` write in-process; the
  `$(cd && pwd)` canonicalize is an existence check on the path git already
  answered; `command -v typos` is no longer captured. The typos exec, jq
  payload parse, and isolation of a missing binary are unchanged.

## [0.6.46]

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

## [0.6.45]

### Changed

- **The hook captures stdin with `hook::buffer_stdin_to`.** GNU Bash forks
  a subshell for `INPUT=$(hook::buffer_stdin)` even when the body is only
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash
  that fork is a process. The `_to` form writes the payload in-process
  with `printf -v`. Synced `hooks/hook-utils.sh` also fuses an optional
  JSON completeness check with field extraction so a caller that was about
  to run `jq` twice spends one process. What the hook checks is unchanged.

## [0.6.44]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope this plugin's hook emits, each only when present as a plain
  id, so the claude-ops per-session report lists this hook with no change to
  the hook itself (#3758). `schema_version` reads `1.1`; no hook behavior
  changes.

## [0.6.43]

### Added

- **Telemetry `data.changed`.** The envelope's `data` carries `changed: true|false`
  on every run that reached typos: true when `applied` is non-empty (at least
  one correction was written into the file), false when typos ran and applied
  none, which is every run in the default report-only mode. The key is omitted
  on a skip arm, where typos never ran. This is what fills the per-session
  observability report's "Rewrote" block (#3755).
  The plugin's hook-telemetry data schema gains the
  optional key, and the suite pins it on a rewriting run and a no-op run.

## [0.6.42]

### Changed

- **`hooks/spelling.sh` reads its kill switch before sourcing the library.**
  `spelling_enabled` was read through `hook::check_enabled`, which only
  exists once the 2,766-line `hook-utils.sh` is sourced, so a DISABLED hook
  parsed the whole library before learning it had nothing to do. The predicate
  is now inlined above the `source` line, in the one shape
  `scripts/check-killswitch-hoist.sh` pins to `hook::is_enabled` (the gate
  scans PostToolUse rows from this change on, so the order cannot drift back).
  Measured on the Linux CI host on three standalone hooks of this shape, N = 15:
  the disabled path drops from 6.1 to 6.5 ms to 3.1 to 3.2 ms against a 1.8 ms
  spawn floor, so a consumer who turns the hook off stops paying for the
  library. Enabled behavior is unchanged.

## [0.6.41]

### Changed

- **Vendored `hook-utils.sh` drops two `buffer_stdin` startup subshells and a
  `tr` exec on every `repo_root`.** Timeout and slice resolution write into
  caller variables (`printf -v`) instead of `$( )` / process substitution,
  because GNU Bash forks a subshell for both even when the body is builtins only.
  `hook::repo_root` strips CR with parameter expansion, the same substitution
  `buffer_stdin` already uses for the payload. New `hook::json_str_object_to`
  builds compact string-field objects without jq, for telemetry data builders
  that only carry strings. Same verdicts; the copy is bumped because
  `scripts/sync-hook-utils.sh` keeps every carrying plugin byte-identical.

## [0.6.40]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.6.39]

### Changed

- **`build_data_json` states why its fallback exists, matching its three sibling
  formatter hooks.** The sentence is taken from `bash-format.sh`, where it is
  byte-identical to the `actionlint-check.sh` and `javascript-format.sh` copies, with
  one deliberate word changed: the siblings say the fallback fires only if
  `jq -n` fails, while this hook's `build_data_json` uses `printf | jq -c`, so
  the sentence names `jq -c`. Copying it verbatim would have stated something
  false about this file.
  No gate was added here. Unlike its siblings, this hook's `FINDINGS_JSON` comes
  from `hook::jq_fields` over classifier output it produces regardless of
  telemetry, so nothing is spent on the unwired path and there is nothing to
  guard.
- **The `RUN_DIR` fallback reuses the precomputed `FILE_DIR`.** It read
  `${root:-$(dirname "$FILE")}`, forking `dirname` on the branch where no repo
  root was resolved, to recompute a directory the hook had already derived
  seventy-odd lines earlier with `${FILE%/*}` and its two special cases. That
  earlier value is what the hook passes to `hook::repo_root`, so the two answers
  were already required to name the same directory; they are now one expression
  instead of two. Single line, one fewer process on the no-repo-root path.

## [0.6.38]

### Fixed

- **The suite's spawn tracer had never worked, and four assertions were passing
  on an empty measurement.** It delivered `PS4` as an exported environment
  variable, but bash overwrites and re-exports `PS4` at startup: `env
  PS4='SENTINEL ' bash -c 'declare -p PS4'` reports `declare -x PS4="+ "`.
  Prefix assignment, `env(1)` and `export` are all discarded alike (`dash` honors
  it; bash does not). So the tracer's pattern matched **0 of 802** trace lines,
  `dirname`, `basename`, the own-frame ceiling and the allowlist assertions were
  all measuring an empty word list, and the fifth assertion failed. `PS4` now
  arrives through a `BASH_ENV` preload, which the traced shell performs itself and
  which preserves the `${FUNCNAME[0]}` attribution the tracer depends on;
  `source` would not, since it pushes a frame. **765 of 803** lines are now
  marked, and a new assertion fails loudly if that count is ever zero again.
- **The jq expectation was stale.** It asserted 2 and the true count is **1**,
  established with a counting `jq` shim on PATH rather than with the repaired
  tracer, so a tracer bug could not substitute one wrong number for another. Only
  `hook::buffer_stdin`'s `jq -e .` runs: `hook::read_file_path` takes the builtin
  fast path on a single-chunk payload and never reaches its jq fallback, and the
  notebook filter is gated on a payload that carries a notebook path. The comment
  documenting the old count went with it.

### Known issues

- **Roughly 40% of this suite has never run in CI.** It gates on a real `typos`
  binary, and the `typos` action lives in the `lint` job while the plugin
  contract tests run in `test-linux`: separate jobs, separate runners, no shared
  PATH, and `typos` appears in neither the CI Python requirements nor the npm
  devDependencies. The suite prints `SKIP: no typos binary` and exits 0. Measured
  by stripping `typos` from PATH: **87 of 144 assertions run**, so 57 never
  execute in CI, including telemetry, config precedence, symlinked roots and the
  write-mode allowlist, not only the trace block.
- **The repaired tracer is blind to a `command`-prefixed external.** `command
  dirname` scores zero on all six spawn assertions, because the traced word is
  `command`, whose type is `builtin`, so the ceiling misses it too. `env dirname`
  is half-caught and an absolute path is caught. Latent rather than live: the
  hook's only use of `command` is `command -v`.

## [0.6.37]

### Changed

- **README carries the hook budget accounting row.** The measured 36.3 to 26.0 spawn-equivalents
  of 0.6.35 and the residual now sit under Requirements, per the hook-budget convention's rule 1.
  Documentation only.

## [0.6.36]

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

## [0.6.35]

### Changed

- **A clean edit costs 28 percent less.** This hook matches every `Write`,
  `Edit` and `NotebookEdit`, so the process count on the path where `typos`
  finds nothing is the cost. Three of sixteen processes are gone: the hook's own
  directory and the edited file's directory are parameter expansions rather than
  `dirname` calls, and the jq that copies `notebook_path` onto `file_path` now
  runs only for a payload that carries one, which no `Write` or `Edit` does.
  Measured 36.3 to 26.0 spawn-equivalents on a Windows Git Bash host, twelve
  interleaved trials against an interleaved `bash -c :` floor; forks fall 31 to
  29 over the same run, and a command substitution costs about half a spawn
  here, so they are counted beside the execs. The README's accounting section
  carries the method and the residual.
- The suite gains a traced case pinning the benign path's shape on a clean
  in-repo Markdown file: no `dirname`, no `basename`, exactly two `jq`, and a
  ceiling of one external process spawned by the hook's own code, allowlisted to
  `typos`. The ceiling is portable because the trace attributes each command to
  the function frame it ran in, so the shared `hook::` path resolver's
  host-dependent `realpath` and `cygpath` calls sit outside the count.
- The directory strip that replaced `dirname` answers `/` for a file directly
  under the filesystem root, as `dirname` did. Without the guard the strip left
  an empty string, which the repo-root resolver read as `.`, the hook process
  CWD. The suite gains a white-box case that runs the hook's own directory
  lines against a root-level path, because no CI host can create one.

## [0.6.34]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.6.33]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.6.32]

### Fixed

- **Telemetry `data.file` can no longer leak an absolute path (#1133).** The
  hand-copied `FILE_REL` block is replaced by `hook::repo_relative_path` in the
  shared `hooks/hook-utils.sh`, which carries the degrade eight of the twelve
  copies lacked: a path the repo-root prefix strip could not make relative
  (mount or symlink mismatch, cygpath disagreement) now comes back as its
  basename instead of an absolute path embedding the developer's username.
  Copies stay byte-identical via `scripts/sync-hook-utils.sh`.

### Changed

- **The typos invocation branches on the degrade.** `FILE_REL` feeds the tool
  argument here, not only telemetry, and a redacted basename resolved against
  the repo root names a different file. The hook now records whether the helper
  degraded and falls back to the absolute path in that case, so the scan still
  reads the edited file while the emitted `data.file` stays redacted. A
  symlinked-root regression case in `hooks/spelling.test.sh` pins it: the
  case fails without the branch.

## [0.6.31]

### Changed

- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.6.30]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.6.29]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.6.28]

### Changed

- **Instruction-surface de-slop (#2891, spelling cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.6.27]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.6.26]

### Fixed

- **tests:** the bundled `-c` merge pin now runs in CI. The real-binary case
  that proves repo `extend-ignore-re` survives `-c` still needs `typos` on
  PATH, which the plugin-gate job does not install, so that case kept
  skipping on every PR. The stub suite now records argv and asserts the hook
  injects `-c <plugin>/config/default-typos.toml` whenever `CLAUDE_PLUGIN_ROOT`
  is set, and does not inject it when the variable is unset. The stub helper
  unsets `CLAUDE_PLUGIN_ROOT` so an ambient host value cannot flip the
  negative case
  ([#3133](https://github.com/melodic-software/claude-code-plugins/issues/3133)).

## [0.6.25]

### Fixed

- **hook:** notebook edits are spell-checked. The `PostToolUse` matcher listed only
  `Write|Edit`, which the harness reads as exact-string alternation rather than a regex, so a
  `NotebookEdit` never reached the hook and notebook content went unchecked
  ([#3133](https://github.com/melodic-software/claude-code-plugins/issues/3133)). Registering
  the tool alone would not have been enough: `NotebookEdit` carries its target as
  `tool_input.notebook_path`, not `file_path`, so the hook would have fired and found no path
  to check. The hook now accepts either key, with an explicit `file_path` still winning, and normalizes
  before the shared reader, which keeps that reader's project-membership and temp-tree scoping
  the single gate a path passes through. `.ipynb` is not on the write allowlist, so a notebook
  is scanned and disclosed, never rewritten in place.
- **hook:** the agent-channel disclosure ceiling is 8,000 characters, down from 12,000. The
  hooks reference caps hook output strings, `additionalContext` included, at 10,000, and
  saves anything past that to a file, replacing it with a preview and a path. The old ceiling
  sat 2,000 characters above that cap, so the hook's own truncation, which keeps the finding
  counts and says that it truncated, could never fire first: a disclosure in that band was
  demoted to a file pointer *after* write mode had already rewritten the file, which is the
  outcome the ceiling exists to prevent
  ([#3133](https://github.com/melodic-software/claude-code-plugins/issues/3133)).

## [0.6.24]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- **README:** deduplicated the hand-written option-scoping preamble against the
  generated options block, which already states both facts (#2698).

## [0.6.23]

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

## [0.6.22]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.6.21]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.6.20]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.6.19]

### Fixed

- **Accurate PATH-miss notices with probe latch wording + `PATH probed:` diagnostic (#2732).** Skip is for this edit (probe re-runs; only the notice latches). Names
  Claude Code environment inheritance vs profile PATH; does not probe nvm layouts.

## [0.6.18]

### Fixed

- **Multi-candidate residual findings no longer render as a single definite
  correction (#2659).** Upstream `typos` returns a correction list and refuses to
  auto-apply when that list has more than one entry; the residual disclosure now
  lists every candidate and marks the finding ambiguous instead of quoting only
  `corrections[0]` as `should be "X"`. Single-candidate and null-correction
  residual arms, and all applied-correction renders, are unchanged.
- **`hooks.json` `statusMessage`** reads `Checking spelling...` rather than
  `Fixing typos...`, matching the default report-only posture that never writes.

## [0.6.17]

### Fixed

- **Write-skip disclosure names the real gate (#2650).** Lockfile basename denies,
  extensionless paths, and extension allowlist misses each get a distinct skip note
  instead of always blaming the extension allowlist.

## [0.6.16]

### Fixed

- **Write-mode allowlist isolates the Clojure data-notation extension** on its own `case` arm with `spellchecker:disable-line` so hygiene spell-check does not treat that extension as the English word "end". A disable-line comment cannot sit after a line-continuation `\` inside the multi-line pattern list without breaking bash parsing.

- **Write mode denies known lockfile basenames** even when the extension is otherwise
  allowlisted (`package-lock.json`, `pnpm-lock.yaml`, `yarn.lock`, `Cargo.lock`, …),
  so generated dependency graphs stay report-only in write mode.

- **Write mode honors an explicit extension allowlist before `--write-changes` (#2650).** The
  read-only scan stays language-agnostic (any edited file). Opt-in write mode no longer rewrites
  unknown extensions, extensionless paths, or fixture/lock/binary-adjacent types. Those stay
  report-only even when the write-in-place option is true. `--write-changes` emits nothing for
  a correction it applies, so an unbounded write path was unbounded blast radius; the allowlist is
  defense in depth on top of `--force-exclude`. Denied paths still surface findings, with a note
  that write was skipped for the extension.

## [0.6.15]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.6.14]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.6.13]

### Fixed

- **Bundled `default-typos.toml` parses again (#1257 follow-up):** `extend-ignore-re` was
  written as a TOML table (`[default.extend-ignore-re]` with the regex as a key), which
  typos-cli rejects with `invalid type: map, expected valid sequence`, so every hook run
  failed as a tool break instead of spell-checking. Now the documented array form under
  `[default]`, restoring both the spell-check and the SHA-corruption guard the file
  exists to carry.

## [0.6.12]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.6.11]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.6.10]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811); widen the valueless-short peel set and keep `-h` value-taking.

## [0.6.9]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811).

## [0.6.8]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

## [0.6.7]

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` returns 2 when jq is present but cannot parse the payload (#2157).

## [0.6.6]

### Changed

- **Shared `hook-utils.sh`: the jq gate now has a fail-CLOSED sibling, and the posture reasoning
  lives at the helper (#2146).** `hook::require_jq` is unchanged and still fails OPEN, with one
  visible skip notice per session, then exit 0. That is the correct posture for every hook in this
  plugin, so **nothing in this plugin's behavior changes**. What is new is `hook::require_jq_blocking`, a
  second named function that denies the tool call instead, for the narrow class of guards whose job
  is blocking an irreversible operation (today only two, both in `guardrails`). A sibling function
  rather than a parameter, because a flag's omitted value would default to fail-open and a guard
  whose flag someone forgot would then fail open *silently*, the exact defect #2146 reports,
  reintroduced at the API. The two postures are now argued together in one block above both
  functions, which is what #2146 asked for: previously each call site asserted a posture in a
  comment and nothing where the decision is made explained it. Synced from `lib/hook-utils.sh`.

## [0.6.5]

### Changed

- **Carries the shared hook library's new `hook::is_enabled` predicate.** `hook::check_enabled`
  exits the process when a plugin is gated off, which is correct for a hook but wrong for a
  caller that must keep running afterward. The resolution is now also available as a predicate
  that returns instead of exiting. No behavior of this plugin changes; the version moves so
  consumers receive the updated library.

## [0.6.4]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `hooks/spelling.sh`: the same `${user_config.*}` shell-form rejection and
    `CLAUDE_PLUGIN_OPTION_<KEY>` export guarantee (plugins reference, "User configuration").

## [0.6.3]

### Fixed

- **Shared `hook-utils.sh`: `hook::jq_fields` now REPORTS a NUL byte in a payload value
  (#2122).** 0.6.1 stopped a NUL from failing the helper's cardinality check, by stripping every
  NUL out of each value. That keeps the helper working, but stripping also silently rewrites the
  value: `--no-verify<NUL>x` arrives as `--no-verifyx`. A caller that owns a block/allow
  verdict then cannot tell a clean payload from one that carried a NUL, and matches against a token
  the payload never held contiguously. The fact is now reported in a new `HOOK_JQ_FIELDS_NUL` global,
  set on EVERY call including every failure path, so such a caller can fail closed on its own terms.
  It is computed from the values as the payload carried them, BEFORE the strip; strip first and the
  flag would read "0" on every payload. Values themselves are unchanged, still stripped, so a
  scanning caller still sees everything after the NUL. This plugin's own hooks do not consult the
  new global, so their behavior is unchanged. Synced from `lib/hook-utils.sh`.

## [0.6.2]

### Fixed

- **Shared `hook-utils.sh`: `env -S` / `--split-string` no longer hides a whole command from the
  git guards (#2124).** `-S` exists so a shebang line can pass OPTIONS to env
  (`#!/usr/bin/env -S -i prog`), so the words it splits out are env's own arguments. The resolver
  spliced them back into the scan but resumed at the COMMAND dispatcher, which read a leading
  option in the split string as the command NAME and gave up. `env -S '-C <dir> git push --force'`
  resolved to no git at all, so every guard built on `hook::git_resolve_index` skipped the command
  unexamined. Parsing now resumes inside env's own option loop. That also keeps env's single chdir
  slot last-wins across the splice, so `env -C a -S '-C b git …'` reports `b`, matching GNU env.
  Synced from `lib/hook-utils.sh`.

## [0.6.1]

### Fixed

- **Shared `hook-utils.sh`: a NUL byte inside a payload value no longer makes `hook::jq_fields`
  come back empty (#2120).** The helper delimits its batched fields with NUL, and a JSON string may
  legitimately encode one, as a `Write`/`Edit`/`NotebookEdit` content field can. jq emitted the raw
  byte, the read split that value in two, the cardinality check saw one value too many, and the
  helper returned non-zero, which every caller treats as "skip", so the hook exited without doing
  its work. Each value is now NUL-stripped INSIDE the jq filter, so the delimiter provably cannot
  occur in a value. Stripping is not a lesser alternative to an encoding scheme, it is the only
  representable behavior: a bash variable cannot hold a NUL byte, and the per-field command
  substitution this helper replaced dropped the byte and kept the rest of the value, so content
  AFTER a NUL is returned and scanned exactly as it was before the batching. Synced from
  `lib/hook-utils.sh`.

## [0.6.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.5.3]

### Fixed

- **A residual finding that moved between the hook's two passes is no longer disclosed as a rewrite
  typos never made.** Classification keyed each residual by `line_num` + token, which assumes both
  passes saw the same file. They need not: Claude Code runs every matching `PostToolUse` hook in
  parallel, and `spelling` and `markdown-format` both declare the matcher `"Write|Edit"`, so a
  sibling formatter can reflow the file between the scan and the write and carry an untouched
  finding to a different line. The moved residual then failed to match its own scan entry and was
  reported as an applied correction, a false mutation disclosure on the one channel this hook
  exists to make trustworthy. Residuals are now matched by token PAIRED WITH their correction
  decision and cancelled by COUNT, so a finding that merely moved still cancels its scan entry, and
  residual line numbers are taken from the write pass's own output rather than the scan's stale
  ones. The correction list is part of the key because one spelling can carry two decisions in one
  file: an occurrence reached by `extend-identifiers` beside one reached by `extend-words`, or a
  fixable occurrence beside a disallowed one. Keyed on the token alone those merge, and the count
  can then retire the fixable entry and disclose the disallowed one instead: a rewrite claimed at
  the wrong line with a blank correction, while the rewrite that really happened goes unmentioned.
  Which scan occurrences a cancellation consumes is chosen by line first: a scan finding sitting on
  a line the write pass reported as residual is cancelled ahead of one that is not, so when nothing
  moved the attribution is exact and only a real reflow falls back to dropping the earliest. Without
  that preference a token appearing three times with only the middle one residual reported the
  residual line as applied and dropped a rewrite that really happened. The count is the guarantee;
  the applied line numbers are best-effort for a repeated finding that genuinely moved. That
  preference is a linear partition over an object lookup rather than a sort over `index`, for the
  same reason the membership check beside it is an object: `index` is a linear scan, and one per
  entry over a cluster of repeats is quadratic. 10,000 repeats of one token measured 31s against
  the 15s handler budget, and 0.07s at the 500 the existing scale fixtures use, so a fixture that
  size cannot see it. Classification runs after the file is already rewritten, so blowing that
  budget is a silent mutation with no disclosure.
  The trade is deliberate and
  one-directional: counting can only UNDER-report an applied correction (a missing disclosure
  line), never invent one. Still unclosed, and stated in the source: a concurrent writer that
  DELETES a finding outright is attributed to typos, which needs file locking no hook-level
  primitive offers.

## [0.5.2]

### Changed

- **Wrapper coaching prose trimmed from the hook's injected reports (#2021, remediation line 3).**
  The hook-surface classification pass marked spelling a hybrid whose wired surface is mostly
  injected wrapper prose around the report-only findings. The per-finding remediation tail ("if
  intentional, add it to extend-words…"), formerly repeated on every residual line, is replaced by
  one trailing pointer for the whole list; the applied-path disclosure keeps its facts (dictionary
  source, no-memory re-correction, allow-list route) at less than half the length; and the
  report-only header drops its option-explainer parenthetical. The finding lists themselves are
  policy-class ground truth and are unchanged: residual findings with the tool's suggested
  corrections, and applied rewrites disclosed on both channels.

## [0.5.1]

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

## [0.5.0]

### Changed

- **Report-only is now the default; write mode is an explicit opt-in (#1809).** The
  write-in-place userConfig default flips `true` → `false` in both the manifest and
  the script fallback, so the out-of-the-box hook reports findings and never modifies a file. A
  dictionary autocorrect is a content mutation the user never asked for (#1257's silent SHA
  corruption is one instance), and an unconditional writer here raced the sibling
  `markdown-format` writer on every Markdown edit with no defined precedence. Claude Code runs
  matching `PostToolUse` hooks in parallel with no ordering primitive. Part of #1809's
  single-writer decision: by default at most one in-place rewriter matches any file class.
  Consumers who want corrections applied set the option to `true`, accepting last-writer-wins
  ordering with any sibling formatter hook that rewrites the same file (disclosed in the README;
  residual scoped-writer overlap is tracked fleet-wide in #875). The write gate now requires the
  literal `true`. The mutating direction is the one that needs the exact opt-in spelling, so a
  typo'd option value stays report-only. Zero-config reporting, disclosure of applied rewrites in
  write mode, and remediation guidance are unchanged.

## [0.4.4]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite, or
  autocorrect then ran on throwaway files that are not project content and carry no project config to
  opt out with; the reported case was `spelling` autocorrecting a shell variable in a scratch
  script and silently breaking it. The guard now rejects a file inside the OS temp tree when the
  project root is outside it. The exemption is deliberate and required: when the project root
  itself lives under temp, its files are still accepted. This repository's own hook suites run
  that way, from a `mktemp -d` fixture checkout. Temp roots come from `TMPDIR` / `TMP` / `TEMP`
  plus the POSIX defaults, canonicalized through the same pipeline the membership comparison
  already uses.
  Synced from `lib/hook-utils.sh`.

## [0.4.3]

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

## [0.4.2]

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

## [0.4.1]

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
  progress. Its partial chunk is kept and a fresh window is armed. Only a window that delivers
  nothing at all is a stall. `read -N` is Bash 4.1+, and these hooks support Bash 3.2+ (macOS
  system bash), so the pre-4.1 path falls back to the delimiter read inside the same re-arming
  loop. Measured: 50 KB drops from ~2100 ms to ~20 ms, 200 KB from ~6800 ms to ~85 ms. Synced
  from `lib/hook-utils.sh`; this plugin's own hook behavior is otherwise unchanged.

## [0.4.0]

### Fixed

- **Every correction the hook applies is now disclosed on both channels.** On the
  all-fixed path the hook emitted nothing at all: no `additionalContext`, no
  `systemMessage`, telemetry only. A rewrite drawn from typos' built-in
  dictionary then reached the file with the only trace being the harness's generic
  "a PostToolUse hook modified this file" notice: no hook name, no word, no
  diff. An acronym or identifier the dictionary maps to an unrelated English
  word was therefore corrupted invisibly, indistinguishably from a benign
  reformat. The hook now reports each applied rewrite, with its token,
  replacement, and line, to Claude via `additionalContext` and to the user via `systemMessage`,
  capped at ten per run with a count of the remainder so the disclosure cannot
  itself become a context flood.
- **The allow-list remediation moved onto the applied-correction path.** The
  "if intentional, add it to `extend-words` / `extend-identifiers`" guidance sat
  only on the residual branch, so it never fired for the corrections that
  actually change file content, the one case where it matters. A
  dictionary autocorrect has no memory: a word repaired by hand is rewritten
  again on the next edit until the repo allow-lists it, and until now nothing
  said so.

### Added

- **A write-in-place userConfig option (default `true`).** Set it to
  `false` for a report-only hook: findings are reported and no file is
  modified. Read from the option's `CLAUDE_PLUGIN_OPTION_*`
  environment mirror, because shell-form hook commands reject
  `${user_config.*}` substitution outright.
- **`data.applied` on the telemetry envelope**: the corrections this run wrote,
  as `{typo, correction, line}`. Additive; `data.findings` keeps its existing
  residual-only meaning and shape.
- **`/spelling:setup check` reports the effective write mode.** The setup
  skill described a single tunable and probed only `spelling_enabled`, so
  with the write-in-place option off it could report the hook fully
  operational to a user who invoked it precisely because spell-fixing was not
  happening. Write mode is now a reported INFO row with its own remediation,
  including the alternative that usually fits better, allow-listing the specific
  words rather than turning every correction off.
- **Stub-driven contract tests for the disclosure surface.** The suite
  previously skipped in full when no `typos` binary was installed, which is the
  CI runner's state, so nothing about this hook was gated there. The
  disclosure, report-only, cap, and telemetry cases now run against a stub
  binary and execute everywhere; the config-discovery and exclusion cases still
  require a real `typos`.

### Changed

- **The hook now scans read-only before it writes.** `typos --write-changes`
  emits nothing for a correction it applies (verified against typos-cli 1.44.0:
  a fully-fixable file exits 0 with empty stdout after rewriting), so a
  write-only run has no information about what it changed. A read-only pass
  captures the pre-write finding set; the applied set is derived as scan minus
  what survived the write, rather than by guessing which findings typos
  considers safe to auto-fix. Cost is one extra typos invocation only on files
  that actually have findings, measured at roughly 80 ms on a 68 KB file,
  against the handler's 15-second timeout. The read-only pass runs first, so a
  run killed at the timeout between the two passes has modified nothing.
  Both passes are guarded identically: an exit 2 with no output is a typos break,
  not an empty residual set, so a write that broke mid-run is reported as a tool
  break instead of being read as "every finding was applied".
- **Classification is one `jq` pass, not a shell loop.** Process-spawn cost, not
  typos, dominates this hook, and a per-finding loop turns a heavily-corrected
  file into the very defect being fixed: the file is rewritten, the handler's
  15-second timeout fires, and stdout is empty. That is silent mutation again, on
  exactly the files where the disclosure matters most. The scan set, the
  residual set, the split between them, and the capped display text are all
  produced by a single invocation, so the subprocess count is constant in the
  number of findings. Both finding sets reach `jq` on **stdin**, never as
  `--arg` values: Windows caps a process command line at 32767 characters and
  typos' jsonlines run about 110 bytes per finding, so an argument-passed set
  broke silently somewhere past ~300 corrections. jq never ran and the hook
  degraded to "could not be summarized" on precisely the typo-heavy files the
  disclosure matters most for. A 500-correction file (past that limit, and the
  scale at which the old per-finding loop timed out) is asserted to disclose all
  500 inside the budget; it runs in about 3 seconds against the real binary. The
  residual key is built and compared as a JSON string inside `jq`, so a token
  carrying a shell or glob metacharacter is data throughout.
- **Residual membership is a hash lookup, not a linear scan.** Classifying with
  `index` over an array is quadratic exactly when the residual set is large, as in a
  minified or generated file where most findings are ambiguous. Measured: 10,000
  all-residual findings took about 15.7 s inside `jq` alone, past the handler's
  15-second timeout, and the file is rewritten *before* classification runs, so
  that timeout lands after the mutation and before any disclosure. The same set
  takes about 0.6 s keyed by object. The scale cases now cover an all-applied
  AND an all-residual set: the applied path alone never touches that branch.
- **The telemetry payload reaches `jq` on stdin too.** `data.findings` and the
  new `data.applied` are uncapped, so roughly a thousand ordinary corrections
  (about 45 KB of JSON) exceeded the same command-line ceiling and the fallback
  would have emitted an envelope reporting `applied: []` for a file this hook
  had just rewritten. A dropped envelope is inside the best-effort telemetry
  contract; one that arrives claiming a heavily-rewritten file was untouched is
  not. The shared `hook::emit_telemetry` still hands the finished payload over
  as an argument (#1595), so an oversized envelope is currently dropped rather
  than delivered. That is the correct failure direction, and what the scale
  assertion pins.
- **The disclosure is bounded by characters, not only by entry count.** Capping
  the list at ten entries does not cap the message: a token or a correction is
  arbitrary text from the file, so ten long ones overrun the 10,000-character
  `systemMessage` cap and the channel truncates or rejects the disclosure,
  after the file has already been rewritten, which is the one outcome this path
  exists to prevent. Rendered tokens are elided at 60 characters and each
  channel carries a hard ceiling, with the truncation stated in the message.
  The telemetry arrays keep the untruncated values.
- Carriage returns no longer leak into the emitted report. `jq` writes stdout in
  text mode on Windows, so a multi-line value returns CRLF-terminated and
  command substitution strips only the last one, leaving a literal `\r` before
  every remaining newline in the escaped context.

## [0.3.4]

### Changed

- **Test scaffolding: migrated `mktemp -p` temp file/dir creation to the portable `mktemp "$DIR/template"` form.** BSD/macOS `mktemp` has no `-p` flag; the directory now rides in the positional TEMPLATE argument instead, which both GNU and BSD `mktemp` accept identically. Test-only, with no hook behavior change. Part of #1527 (`spelling.test.sh`).

## [0.3.3]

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

## [0.3.2]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin. This is the same
  fix already applied to `session-flow` and `rate-limits` in #1393.

## [0.3.1]

### Changed

- Sync of the shared `hook-utils.sh`: the git-option parser distinguishes `--config-env`
  (an env-var name) from `-c`/`--config` (an inline value), and a `--config-env` alias for
  a guarded subcommand is refused by shape rather than by resolving the environment
  variable's value (`#740`). No behavior change for this plugin, which does not inspect git
  config values; shipped so consumers receive the shared library update.

## [0.3.0]

### Added

- **`statusMessage` declared on the hook's `hooks.json` handler** (hook-observability
  convention, `docs/conventions/hook-observability/`): a spinner label ("Fixing
  typos...") now shows while the hook runs. Config-only, with no runtime
  behavior change.

## [0.2.0]

### Changed

- **Removed the opt-in config-gate.** The hook now runs `typos --write-changes`
  unconditionally on every `Write`/`Edit`, matching `markdown-format`'s existing
  unconditional pattern, because typos ships a built-in spelling dictionary and needs
  no configuration to be useful. Previously the hook silently no-op'd on any
  repo without a hand-authored `typos.toml`/`_typos.toml`/`.typos.toml`/
  `Cargo.toml`/`pyproject.toml`, defeating the plugin's zero-config auto-fix
  purpose on exactly the repos it was meant to help. A consumer typos config,
  when present, is still discovered and honored automatically by typos itself
  (allowlist/exclude). This hook never re-implemented that discovery and
  still doesn't; only the activation gate is removed.

## [0.1.0]

### Added

- Initial release: a `PostToolUse` hook that runs `typos --write-changes` on
  `Write`/`Edit` of any file, gated on a consumer typos config
  (`typos.toml`/`_typos.toml`/`.typos.toml`/`Cargo.toml`/`pyproject.toml`)
  found by an ancestor walk-up, mirroring the `python-format`/`markdown-format`
  plugin pattern. Residual (unfixable) findings surface via `additionalContext`
  with remediation guidance pointing at `extend-words` / `extend-identifiers` /
  `extend-ignore-re` allowlist entries. Advisory only, never blocking the edit.
- `hook-telemetry` conformance: emits a schema-valid envelope
  (the plugin's hook-telemetry data schema) via the
  shared `hook::emit_telemetry` helper.
- `/spelling:setup check|apply` skill for prerequisite verification.
