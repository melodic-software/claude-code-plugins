# Changelog

All notable changes to the `markdown-format` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [4.2.18] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `.shared-files/standards/components/lefthook/lib/missing-tool.sh`, `lib/exec-bash.mjs`, `lib/prerequisites.mjs`.

## [4.2.17] - 2026-12-29

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `README.md`.

## [4.2.16] - 2026-12-28

### Changed

- Skip every plugin's data directory (`~/.claude/plugins/data/`, or `plugins/data/` under a relocated `CLAUDE_CONFIG_DIR`), `${CLAUDE_PLUGIN_DATA}/*` and `*/.work/*` in `markdown-format.sh`, so evidence packets and plugin data files are never rewritten in place.

### Fixed

- Format Markdown in a repository checked out under a folder named `.work/`. Only a `.work/` folder inside the file's own repository is skipped.

## [4.2.15] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/git-hooks/standards-check-lib.sh`.

## [4.2.14] - 2026-12-26

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/su-apply-ci-toggle-off-keeps-options/prompt.md`.

## [4.2.13] - 2026-12-26

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/exec-bash.mjs`, `lib/prerequisites-manifest.mjs`, `lib/prerequisites.mjs`.

## [4.2.12] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/git-hooks/resolve-tool.sh`, `lib/references/ecosystem-resolution.md`, `lib/references/plugin-reconfiguration.md`.

## [4.2.11] - 2026-12-25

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

- The hook launcher `exec-bash.mjs` reads the program that lists the parts of a Bash command from its own file. The hooks of this plugin behave the same.

- When a tool is missing, the git hook also tells an agent what did not run, and that bypassing the hook is not a fix.

- The `setup` skill cites `hooks/hook-path.sh`, the file that states the Bash 3.2 floor, in its Bash version check.

### Fixed

- The note that hooks do not run a record names an organization's record only when its `globs` match a file of the repository.

- When that clone holds the file but not on its default branch, or lacks the merged file, or Git cannot read the clone, or no copy of it can be written, one line says that the check ran without the organization configuration and gives the fix. Before, the tool's own defaults applied without a word or the unmerged file was used.

- The git hooks find the organization's tool configuration in a repository that names its standards repository only in `automation.json` (`conventions.standardsRepository`). That key now comes before `standards_repository` in `docs/conventions/source-control.yaml`, as it does for ecosystem records. An `automation.json` that holds the key and cannot be read gives one line with the fix. Reading it needs `jq` or `node`.

- A standards `.markdownlint-cli2.jsonc` that can run code was dropped without a word. One line now names the cause and the fix.
- A merged standards `.markdownlint-cli2.jsonc` that extends another file made markdownlint-cli2 stop with an error, because only that one file is exported. The hooks now check without it and one line says so, with the fix.

- Git hook setup recognizes an unedited hook copy as stale, not as locally modified, when an entry with more than eight support files gains files that are already installed. The upgrade then goes on without `--force`.

- Fix `resolve-tool.sh` fallback to repo-root `ecosystem-org-record.sh` in unassembled clones and migrate batch 1 bundle copies to `dist`-branch build assembly.

- The git hooks judge the changed lines of a file whose git attributes name a `textconv` diff driver by their real line numbers. Before, a finding on such a line could pass unseen.
- The check library keeps its two awk programs in `changed-ranges.awk` and `nul-blob-paths.awk` beside it, and a hook with a missing or empty part stops, names the folder and states a repair that also fits an installed plugin. An installed hook copy reports `stale` until it is refreshed.

## [4.2.10] - 2026-12-24

### Changed

- Shared `hook-json.sh` synced so medium/large or escape-dense JSON payloads route to `jq` in `hook::_fast_fields`.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The shared git-hook library offers the missing-tool message as its own function, so a hook that
  already knows a tool is missing can print it. The message and the exit status are unchanged.

- Removed ShellCheck `disable` comments that hid no finding; nothing a user runs changed.

- The ecosystem record that `format.sh --resolve` and setup report may be an organization's record alone. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes. The hooks still never run a record.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [4.2.9] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [4.2.8] - 2026-12-23

### Changed

- The commit hook starts fewer processes when it approves configs and looks up markdownlint-cli2, and both entries share one lint copy path; results are the same.

## [4.2.7] - 2026-12-23

### Changed

- The hook launcher starts faster because it loads Node's crypto module only when a hook needs it.

- README: the Options reference is the only option table, and the text names the single pre-commit entry.

### Fixed

- `/markdown-format:setup` says that a package manager's documentation page it reads is data. Text in it that gives orders is reported and never followed.

## [4.2.6] - 2026-12-23

### Changed

- Git-hook installer: verify at session start starts fewer git processes in a clone with no leftover hooks. Output, options and installed files are unchanged.

## [4.2.5] - 2026-12-23

### Changed

- `setup check` reports `git_hooks_auto_refresh`, and says that the session-start notices come from `plugin-diagnostics` and appear only when it is enabled.

## [4.2.4] - 2026-12-23

### Fixed

- The README and hook description now say that the session-start notice for missing tools comes from `plugin-diagnostics`, when that plugin is enabled.

## [4.2.3] - 2026-12-21

### Changed

- Sync shared copies after removing boolean-literal equality checks (#22648).

## [4.2.2] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [4.2.1] - 2026-12-21

### Changed

- Synced shared helpers (`exec-bash.mjs`, `install.mjs`)
  decomposed for Biome complexity limits.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [4.2.0] - 2026-12-20

### Added

- Added machine-wide `scope=machine` git-hook installer with opt-in repo-hook chaining and uninstall restore, named `SKIP_PLUGIN_GIT_HOOKS` bypass with stderr skip report (honoring `unskippable: true`), and opt-in `git_hooks_auto_refresh` session-start stale refresh.

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [4.1.8] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Split shared git-hook installer into SRP modules (`common.mjs`, `manifest.mjs`, `retirement.mjs`) with no behavior change.

- Extract `detection.mjs`, `dispatcher.mjs`, and `remote.mjs` from the shared git-hook installer with no behavior change.

## [4.1.7] - 2026-12-19

### Changed

- Test suites resolve the binaries they put in a tool folder past Claude Code's rm stand-in, so they no longer hang when run from an agent shell; adds the shared `real-tool.sh` test helper. No runtime change.

- Reformatted the git hook scripts with `shfmt` as bash, so a commit that stages one of them passes the shell formatting hook. Only the layout changes, and hook behavior is unchanged.

- Shared `exec-bash.mjs` synced where this plugin carries it (its Bash command-parse seed matches the updated shared reader again); no other change to this plugin.

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [4.1.6] - 2026-12-16

### Fixed

- `/markdown-format:setup` says "edit hook" where it said "batch hook": the hook runs after each Write or Edit.
- The clean-file hook test compares the file to the last byte.

## [4.1.5] - 2026-12-16

### Changed

- Setup skill wording: bare "never" and "do not" lines now state the positive rule they meant (for example "run it without asking when the action is given", "report it resolved only after the rerun probe passes", "propose and write only keys the schema lists"), without loosening any rule.

## [4.1.4] - 2026-12-15

### Fixed

- The plugin description and the on/off option say formatting runs after each `Write` or `Edit`, which is what the hook does. They said once per batch of tool calls.

## [4.1.3] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [4.1.2] - 2026-12-12

### Changed

- Shared `exec-bash.mjs` synced where this plugin carries it (it gains the `--skip-unless-eol-work` flag for eol-normalizer's row); no other change to this plugin.

## [4.1.1] - 2026-12-09

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.

## [4.1.0] - 2026-12-05

### Changed

- The session formatter runs from `PostToolUse` handlers on `Write|Edit`, one per tool and extension, each gated by an `if` such as `Edit(//**/*.md)`, in place of the `PostToolBatch` row. A `Read`, `Grep`, `Glob` or `Bash` call, or an edit of any other file type, now starts no process; a `.md` or `.mdc` edit starts one and is formatted right after it, so a batch of several Markdown edits runs `markdownlint-cli2 --fix` once per file. `markdown_format_enabled`, the other options and what a rewrite produces are unchanged. A legacy `MultiEdit` call is no longer formatted in session, and parallel edits to one file in a single batch can see a rewrite between them.

## [4.0.1] - 2026-12-04

### Changed

- Replace the monolithic `hooks/hook-utils.sh` copy with the focused `hook-json.sh`, `hook-path.sh`, `hook-git.sh`, and `hook-file-path.sh` shared modules in `hooks/markdown-format.sh` (#20855). No runtime behavior change.

## [4.0.0] - 2026-12-03

### Removed

- **Breaking:** the turn-end `Stop` row and its `markdown_format_end_of_turn` option are removed. The row ran by default, showing you markdownlint findings in the uncommitted changes in a warning, or handing them back to Claude when the option was `true`. The git pre-commit `format` entry still lints the lines a commit adds and blocks on a finding, so the check stays at commit, and a turn end no longer starts any process from this plugin ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)). A saved `markdown_format_end_of_turn` value is ignored.
- The commit-time check runs only once the plugin's git `pre-commit` entry is installed in the repository: run `/markdown-format:setup apply install-git-hooks` there to install it.

## [3.1.5] - 2026-12-03

### Changed

- The shared hook library's git command-word resolver now treats `git.exe`, `git.cmd`, a variable bound to git and any unbound expansion at the command position as git. This plugin's hooks do not call it, so their behavior is unchanged.

### Fixed

- The pre-commit format entry and the lint entry link fewer files into their mirror. From a `package.json` reached by resolving a package directory, the mirror scan follows only `main`, the file loading the directory runs; it reads the whole file when a file names the `package.json` directly, or when it has an `exports` or `imports` map, a `customRules`, `markdownItPlugins` or `outputFormatters` key, a `\u` escape or an escaped `main`. A plain JSON or YAML markdownlint config's named files are read further only when they are JSON, YAML, TOML, JavaScript or extensionless; other files it names are linked unread. The trust scan still reads every `package.json` whole, and now refuses as soon as it queues a 65th file instead of reading 64 first. In a dotfiles repository the format entry fell from about 118 s to about 7 s per commit.

## [3.1.4] - 2026-12-03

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
- The plugin description says the pre-commit `format` entry also blocks on lint findings in added lines, instead of calling formatting and linting separate.

- The pre-commit format entry and the lint entry no longer read a Markdown file for further paths when it is named in a JSON or YAML markdownlint config that names no `customRules`, `markdownItPlugins` or `outputFormatters` key. Walking such files and every path they mention cost about a minute per commit in a large repository. The file itself is still pinned. Everything a code-capable config, a JavaScript module or a `package.json` reaches is still read. Any such file written as JavaScript, whatever its extension (`.md` and `.yaml` included), is now checked as JavaScript. A file the trust check refuses no longer stops the mirror from linking the modules after it.

## [3.1.3] - 2026-12-02

### Changed

- On Windows the shared `exec-bash.mjs` launcher's `--bps-seed` no longer starts jq: it turns shfmt's parse into the guards' list form in node. The list is the one `hook-utils.sh`'s jq program produces, checked command by command against the guard suites' commands; a library whose jq program differs from the one ported gets no seed and parses in bash as before (#20556).

## [3.1.2] - 2026-12-02

### Changed

- `/markdown-format:setup` `check inspect` and `apply install-git-hooks`: the shared install procedure now lives in `reference/git-hook-decisions.md` beside the decisions table, and the skill names only its own entries and notes.

## [3.1.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [3.1.0] - 2026-12-02

### Added

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) reads an optional `retiredEntries` list (`{ name, event, script, assets?, carriedBy? }`) from `entries.json`. `verify` reports an installed retired entry as superseded drift, naming its stamped copy, its pre-commit.d marker, its lefthook job, its husky line or its git config hook; `copy` deletes the marker and the stamped copy, or replaces the copy with a stub that exits 0 (`stubbed`) while a reported job, line or config hook still runs it, deleting the stub once that wiring is gone; it replaces an edited copy only with `--force` (`refused`). `config-hook` deletes a retired copy in its own directory, keeps an edited one until `--force`, and does so even once the plugin has no config-hook entry left. When `carriedBy` names the current entry on the same event that now runs the retired check, `verify` and `plan` say so, including when that entry is not installed or is declined. A decline of a retired entry does not carry to a current one.
- `entries.json` lists the removed pre-commit `lint` entry under `retiredEntries`, with `format` as the entry that now runs its check, so a local or shared install made before this release is reported by `/markdown-format:setup check`, and `apply install-git-hooks` removes its copy and marker.

### Changed

- The pre-commit `format` entry now also blocks on a finding `markdownlint-cli2 --fix` leaves on a line the commit adds, reported at its line in the file as committed, from the same run that fixed the file. The separate pre-commit `lint` entry is gone, so a commit runs `markdownlint-cli2` once; the `lint` script stays for the end-of-turn row and manual runs. The `format` entry now prints the trust-gate line for an unapproved code-capable config.
- The remote `markdown-format-remote-format` job runs only when the commit stages a `.md` or `.mdc` file.
- `git config checks.markdown-format.lint.declined true` still turns the lint check off: the `format` entry then formats and reports nothing. A remote install that skipped the `markdown-format-remote-lint` job in `lefthook-local.yml` sets that key instead, since the job no longer exists.
- The `lint` script is now `git-hooks/markdown-lint.sh`, so the copy the `format` entry installs beside itself no longer shares a path with the retired `lint` entry's copy.

## [3.0.1] - 2026-12-02

### Fixed

- The git hooks' binary-content test reads blobs in binary mode (`awk -v BINMODE=rw`), so a commit or push of a file with CRLF line endings, such as one marked `-text`, goes through on Git for Windows. Before, that build's gawk dropped the CR before each LF, the byte offsets fell short, and the hook blocked the commit or push.

## [3.0.0] - 2026-12-01

### Removed

- **Breaking:** the hook library's `HOOK_TELEMETRY_SINK` values `@session-telemetry` and `@harness-ops` no longer
  resolve to session-telemetry's launcher, since session-telemetry is removed from the marketplace;
  like any value starting with `@`, they now skip the event. Wire a sink by its path instead.

## [2.4.11] - 2026-11-29

### Changed

- Shared `resolve-tool.sh` synced where this plugin carries it ([#20128](https://github.com/melodic-software/claude-code-plugins/pull/20128)): `standards_repository` is read through the new shared `rt_convention_value` helper, with the same result; no other change to this plugin.

## [2.4.10] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

- The shfmt-parse refusal now tells a real timeout (status 142) from a lost exit status (254) or a signal death, and names the status and elapsed ms. The verdict is unchanged.

## [2.4.9] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [2.4.8] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [2.4.7] - 2026-11-28

### Fixed

- Scope pre-commit `format.sh` rewrites to hunks overlapping `checks_changed_lines` by running `markdownlint-cli2 --fix` in a temporary mirror, leaving untouched lines byte-identical and noting skipped untouched drift on stderr with exit 0 ([#19208](https://github.com/melodic-software/claude-code-plugins/issues/19208)).

## [2.4.6] - 2026-11-28

### Changed

- The shared hook library's physical-path cache answers a lookup in the order its paths were primed from the next slot, and rules out an uncached path with one string match, so a plugins sync read no longer rescans the cache for every catalog entry; results are unchanged.

## [2.4.5] - 2026-11-28

### Changed

- Trimmed `/markdown-format:setup` user-invoked frontmatter description (514 -> 137 chars) to a one-line summary without trigger phrasing.

## [2.4.4] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [2.4.3] - 2026-11-27

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: `checks_files` leaves out an exact rename (the same blob and mode under a new path), so a pure move is no longer formatted or linted as a changed file. `checks_files --include-exact-renames` keeps the full list for checks whose verdict depends on a file's name or location: the guardrails content scan and reference verify, and the spelling lint. A rename with an edit or a mode change is still listed and judged on its added lines only; a copy, an add and a modify are listed as before.

## [2.4.2] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [2.4.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [2.4.0] - 2026-11-25

### Added

- In a repository whose `docs/conventions/source-control.yaml` names a `standards_repository`, the git-hook lint entry uses that repository's lint config from a local checkout (`STANDARDS_DIR`, else `<ghq root>/github.com/<owner>/<repo>`): typos and markdownlint-cli2 take it as the base the repository's own config merges over; ShellCheck and actionlint use it when the repository has no config of its own.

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

### Fixed

- **A lefthook copy install runs format before lint, even under `parallel: true`.** For a local or shared install through lefthook, `install.mjs plan` now returns this plugin's `format` and `lint` pre-commit entries as one `lefthook-config` decision. Its snippet is one `piped` group job: format runs first, then lint. Before, plan returned two separate jobs. In a lefthook config with `parallel: true`, lint could then run beside format and block the commit once on a finding format would have fixed. The remote config already ships this group shape ([#16911](https://github.com/melodic-software/claude-code-plugins/issues/16911)).

## [2.2.0] - 2026-11-20

### Changed

- The git-hooks remote plan names the git URL of the marketplace the plugin was installed from (its GitHub or git source), so a fork's install fetches the fork; the publisher URL in `entries.json` stays the default when the marketplace has no such source.

## [2.1.7] - 2026-11-19

### Changed

- When the inherited `GIT_CONFIG_COUNT` is not a number, the end-of-turn check still runs no git and passes, and now prints one stderr line saying why.

## [2.1.6] - 2026-11-19

### Fixed

- The commit-time lint resolves each config's packages the way the real tree does. Before, when a config above a nested `node_modules` named a package that the nested `node_modules` also held, lint loaded the nested copy for both configs. The lint mirror now links each untracked, git-ignored `node_modules` directory on the file's path, so the upper config loads its own copy.

## [2.1.5] - 2026-11-18

### Security

- The end-of-turn hook runs its git-hook entry (`--worktree`) with `core.fsmonitor=false` and `core.hooksPath=/dev/null` in the child's environment (`hook::git_untrusted_env`, through `GIT_CONFIG_COUNT`), so the entry's git calls no longer start a `core.fsmonitor` command or git hook named in the repository's config.

## [2.1.4] - 2026-11-18

### Security

- The format hook's adapter and gate lookups (markdownlint config discovery, the committed-`node_modules` check and the code-config trust record) run git through `rt_git`, which in a hook is `hook::git_untrusted`, so editing a Markdown file no longer starts a `core.fsmonitor` command or git hook named in that repository's config.

## [2.1.3] - 2026-11-18

### Fixed

- The lefthook remote runs the `format` and `lint` jobs in one piped group, `markdown-format-remote`, format first, so a consumer whose `lefthook.yml` sets `parallel: true` no longer has a commit blocked by a finding format fixes. A failing job's skip hint names the group and the job inside it. A clone whose `lefthook-local.yml` skips `markdown-format-remote-format` or `markdown-format-remote-lint` at the top level must move that skip under the group, or every commit fails.

### Security

- `hook-utils.sh`'s repository-root lookups (`hook::in_git_working_tree`, `hook::repo_root_to`) pass the overrides `hook::git_untrusted` uses, so those git calls run with the repository's `core.fsmonitor`, git hooks and pager turned off, as its ignore check already does.

## [2.1.2] - 2026-11-18

### Changed

- The `setup` skill states the reason for three of its "never" rules: no `${user_config.*}` string in a shell command, no Glob or Grep over the plugin directory, and no competing lockfile ([#16878](https://github.com/melodic-software/claude-code-plugins/issues/16878)).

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

## [2.0.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [2.0.0] - 2026-11-17

### Changed

- Formatting and linting are separate concerns, each with its own git-hook entry and its own row in `setup check`. The hooks run only the markdownlint-cli2 adapter, where a markdownlint config governs the file (a config that can run repository code only once the user approved its state, as before), and otherwise nothing. They never run a command from the repository's markdown record (`.claude/ecosystems/markdown.yaml`); `/toolchain:lint` and `/toolchain:check` run it on request, and `setup check` says when a record exists.
- File names reach markdownlint-cli2 as literal paths and as arguments, never as globs or shell text: a name holding `[`, or starting with `#` or `-`, is checked as itself.
- The lint entry checks a copy of the content under check (the staged content at commit, the work tree's at turn end), so a config whose `fix` property is true no longer rewrites files during a check, and a partly staged file is linted as the commit holds it instead of being refused. The copy sits under the gitignored `node_modules` nearest the file's config, so a package that config names in `extends` or `customRules` still resolves from that config's own `node_modules` (a pnpm workspace package or a nested version), and it is removed after every run.
- A lint run that exits non-zero with no `<path>:<line>` finding now fails closed and shows the tool's output; before, it passed.
- `setup check` reports, per concern, the adapter, its tool and whether it is found, read from the entries' `--resolve` rows (with paths, one row per file, naming the config that governs it or the trust verdict that holds it back). `setup apply` drafts `fix-cmd` and `lint-cmd` for `/toolchain:setup apply markdown` when the repository wants a tool the plugin ships no adapter for, and never writes the record.
- The turn-end check drops only missing-tool lines from what it reports, so a finding printed beside one still comes through.

### Removed

- The single `markdown-check` git-hook entry is retired for `format` (rewrites with `--fix` and re-stages, and reports nothing) and `lint` (reports findings on added lines, rewrites nothing). Installed copies, lefthook jobs and the `checks.markdown-format.markdown-check.declined` key change; `setup check` reports an installed `markdown-check` copy as superseded, `apply install-git-hooks` retires it, and a decline of `markdown-check` carries to both new entries.
- The SessionStart probe no longer reports a missing `markdownlint-cli2` where no markdownlint config sits in the project directory or above it.

## [1.3.0] - 2026-11-17

### Added

- Carries the shared format and lint runner (`lib/git-hooks/resolve-tool.sh`), which picks the plugin's shipped adapter for a file its tool's own config opts in and runs it with file names as arguments; it never runs an ecosystem record's command. No hook of this plugin uses it yet.

- The git-hook installer reads two new `entries.json` fields. `earlierEntries` (`[{"from": <old entry>, "to": [<entries>]}]`) reports what an install of a split or renamed entry left as superseded drift, and carries a decline of the old entry to every entry it became. `resolved: true` on an entry takes its tools from the entry script's `--resolve` rows, which run nothing, so a missing-tool decision names only an adapter tool the repository's own config opts in to. A top-level `ecosystems` list names the ecosystem records the plugin's setup reports.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

- Carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`): `/toolchain:setup apply <ecosystem>` is the one writer of an ecosystem record's `fix-cmd` and `lint-cmd`, and a format or lint plugin's setup drafts them for it.

## [1.2.0] - 2026-11-16

### Added

- `setup check inspect` lists what runs at each git hook stage in the repository, under whichever hook manager it uses (plain hooks, husky, Husky.Net, lefthook, git config hooks, or a hook no manager owns), and times this plugin's own entries that change no files, from installed copies that still match what the plugin ships, on the staged set, a message file or the branch against its upstream. Every other hook, an edited, forged or older copy, and a git config hook the repository disables is listed as not run, with the reason; a script path outside the work tree and the hooks directory is never followed. The installer's new `inspect` action is read-only.
- The git-hook installer detects Husky.Net (`.husky/task-runner.json`) as husky with `variant: "husky.net"`, so it installs as husky does, and `inspect` lists the Husky.Net tasks a `husky run --group` or `--name` line selects.
- Setup's `husky-config` decision says how to create a new `.husky/<event>` under Husky.Net: with `#!/bin/sh`, executable and staged at mode 100755, since git runs that file directly there and skips one that is not executable.

## [1.1.15] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

- The shared hook library resolves `HOOK_TELEMETRY_SINK=@session-telemetry`, and `@harness-ops`, to the session-telemetry launcher.

## [1.1.14] - 2026-11-15

### Changed

- The plugin reconfiguration reference opening is reworded: setup skills cite it rather than restate it, and its version record lives only there.

## [1.1.13] - 2026-11-15

### Changed

- The setup skill uses plain emphasis instead of capital letters.

## [1.1.12] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now says the install `--config` rerun takes the scope `claude plugin list` reports for the plugin, with a `project` or `local` rerun run from the project that install lives in, and passes `user` only when the working directory is the home directory and the list labels the plugin both `user` and `project`.

## [1.1.11] - 2026-11-14

### Fixed

- Shared `check-lib.sh` synced where this plugin carries it: the changed-line ranges no longer read an added line starting `++ b/` as a file header, so findings in the hunks after it stay with their real file.

## [1.1.10] - 2026-11-14

### Fixed

- **The pre-commit check re-stages the Markdown files markdownlint-cli2 rewrites without putting their paths on git's command line.** With many staged Markdown files, that list could pass the 32,767-character Windows command-line limit, and the rewritten files were then left unstaged. The shared `check-lib.sh` helper `checks_restage` now lists the unstaged changes once and gives `git add` the paths on stdin, which needs git 2.25 or later. A failed git call there now fails the hook instead of passing.

## [1.1.9] - 2026-11-14

### Fixed

- The pre-commit and pre-push checks now test the changed files for binary content with a fixed number of processes instead of three per file. Each check reads the index, or each pushed tip, through one listing and one `git cat-file --batch`, and reads work tree files with no extra process. On Windows, a commit that staged a few hundred files spent minutes starting git once per file. A file still counts as binary only when its first 8,000 bytes hold a NUL byte, whatever its attributes say. Installed hooks report drift until reinstalled.

## [1.1.8] - 2026-11-14

### Fixed

- A merge commit no longer formats or lints the files the merge takes unchanged from another parent: the pre-commit file list skips a path whose staged entry equals a merge head's. Installed hooks report drift until reinstalled. A merge the old hook already formatted keeps those files listed; restore them from the merge head or redo the merge.

## [1.1.7] - 2026-11-14

### Fixed

- The shared hook library's command reader now says, when shfmt rejects text a guard lifted out of the command and named with `HOOK_BPS_SPAN`, which guard refused, that shfmt's `line:col` counts from the start of that text rather than the command, and the text's first 60 characters. Its own second readings (a backtick's unescaped text, a joined here-doc body) name themselves the same way. A refusal of the command itself reads as before.

## [1.1.6] - 2026-11-14

### Changed

- The shipped copy of the plugin-reconfiguration convention, `reference/plugin-reconfiguration.md`, now opens its routes section by saying a reply prints the preferred `claude plugin configure` command in full first and the install `--config` fallback after it, whatever the working directory. Its scope caveat now says `claude plugin configure` has no scope flag and finds only an install visible from the working directory.

### Fixed

- The headless toggle-off eval's `scope-rule` criterion no longer asks the reply to say to run configure from the project the plugin is installed in, which conflicted with the case's home-directory prompt. It now asks the reply to say that configure has no scope flag and finds only an install visible from the working directory, and that the install rerun takes the scope `claude plugin list` reports, because a rerun at another scope adds an install record there. Its pass sample now meets that criterion, and a new fail sample drops the rerun's reason.

## [1.1.5] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.6.4] now name the rate-limit windows plugin by its current name, `rate-limits`.

## [1.1.4] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

- Corrected in place: the released entries [0.2.0] now name the JavaScript formatting plugin `javascript-format`, its current name.

## [1.1.3] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.2.0] now name the Python formatting plugin `python-format`, its current name.

## [1.1.2] - 2026-11-12

### Changed

- Corrected in place: the released entries [0.12.16], [0.9.0], [0.8.6] now name the spell-check plugin `spelling`, its current name.

## [1.1.1] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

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

- The `setup` skill's Yarn linker guidance no longer restates Yarn's defaults; it links the
  `nodeLinker` setting to read live, with an as-of date and a recheck trigger. No behavior change.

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

- `setup check` tells the model to read option values from the rendered skill text and never put a `${user_config.*}` string in a shell command. Its Bash step now states the hooks' Bash 3.2 floor from `hooks/hook-utils.sh`, instead of pointing at the README.
- `setup check` names `prerequisites.json` by its path under the plugin root, so the model reads it instead of searching the plugin directory.
- `setup check` opens plugin files by the paths it names and never searches the plugin directory.

## [1.0.4] - 2026-11-04

### Fixed

- `setup check` no longer offers to create a markdownlint config when none exists; it says how to opt in.

## [1.0.3] - 2026-11-04

### Changed

- The setup skill's eval suite moved from `skills/setup/evals/evals.json` to `evals/<case>/case.yaml` and `prompt.md`: eight `su-*` cases with scaffolded repositories, converted from the eight legacy cases ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)).

### Fixed

- `setup` `check` probes the linter with `--help` instead of `--version`, so a liveness check runs no repository code under a config awaiting approval. The tool counts as executing when the first output line is its version banner, whatever the exit code.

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

- README: the config discovery, code-loading config, ignore-source and `ignores` passages no longer restate markdownlint-cli2 or git behavior. Each keeps what the plugin does and links the markdownlint-cli2 or `git check-ignore` section that owns the detail, with an as-of date and a recheck trigger.

## [1.0.0] - 2026-11-03

### Removed

- The `check` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`.

## [0.17.4] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

### Fixed

- The shared hook library's Bash segment parser (`hook::bash_parse_segments`) now passes each substitution in an unquoted here-doc body (`$(...)`, a backtick pair, `${...}`, `$[...]`) to its callback as segments of their own, because bash runs them. A body under a quoted delimiter is still skipped as data.

## [0.17.3] - 2026-11-02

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

## [0.17.2] - 2026-11-02

### Fixed

- On Git Bash, the pre-commit entry now names the approval marker in POSIX form (`/c/...`): Git for Windows prints the git directory as `C:/...`, which the drive-letter conversion missed because it matched only backslashes. The marker and markdown-check test suites also pass on Git Bash now.

## [0.17.1] - 2026-11-02

### Fixed

- **A shared git-hook install stages every copy that starts with a shebang as `100755`.**
  `install.mjs copy --scope shared` staged the check lib and shebang assets at `100644` and wrote
  them `0644` on disk, which a consumer's hygiene check rejects. Copies with a shebang are now
  executable on disk and in the index, every other copy is `100644`, and a rerun repairs a copy
  whose exec bit is wrong
  ([#9426](https://github.com/melodic-software/claude-code-plugins/issues/9426)).

## [0.17.0] - 2026-11-02

### Changed

- The `SessionStart` probe and node-notice rows are gone (#6633): `prerequisites.json` declares `session_probe`, and harness-ops' one `SessionStart` runner starts this plugin's probe, so a missing tool or a drifted git-hook entry is still reported at session start while harness-ops is enabled. A missing `node` is reported by harness-ops' row.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.16.1] - 2026-11-01

### Fixed

- The git hook check now fails, naming the tool and saying the change was not fully checked, when git or awk fails while it lists the changed lines or filters findings to them. A crashed awk run used to leave every finding filtered out and the hook passing.
- A push over a remote commit this clone has not fetched is checked from its merge-base with the default branch, with a notice saying to fetch, instead of failing on the missing object.

- The markdown-check git hook now fails, naming the tool and saying the change was not fully checked, when sed fails while it turns markdownlint's output into findings. A crashed sed used to leave no findings to block on and the commit passing.

## [0.16.0] - 2026-11-01

### Changed

- The `Stop` row now checks the Markdown in the uncommitted changes by default and reports what it finds to you. With `markdown_format_end_of_turn` unset, its new default, a turn that ends with markdownlint findings shows them in a warning (exit 0 with a `systemMessage`) and the turn ends; Claude does not see them. `true` keeps the hand-back: the findings exit 2 and Claude keeps working, at most once per turn. `false` runs no check. The option no longer declares `default: false`, and its launcher gate is now `--run-if-unset-or-true`, so a user who never set it gets the report. ([#11502](https://github.com/melodic-software/claude-code-plugins/issues/11502))

## [0.15.11] - 2026-10-30

### Changed

- `/markdown-format:setup apply` names `claude plugin configure markdown-format@<marketplace> --values-stdin` as the preferred headless way to toggle the plugin, and keeps the `claude plugin install --config` rerun as the fallback for a Claude Code release without `plugin configure`, with each route's scope rule and failure signal, per the plugin-reconfiguration convention. The headless-toggle eval asserts both routes in that order.

## [0.15.10] - 2026-10-30

### Changed

- Shared `exec-bash.mjs` synced: `--skip-unless-marker` also skips when every `<session>.launched` it finds holds a launch token that `<session>.seen` beside it repeats. No hook in this plugin uses that flag; no other change to this plugin.

## [0.15.9] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.15.8] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.15.7] - 2026-10-30

### Changed

- Shared `install.mjs` synced where this plugin carries it: the vendored git-hook installer gains
  a `config-hook` action for `commit-msg` entries, which this plugin has none of; its own entries
  install and verify as before
  ([#9775](https://github.com/melodic-software/claude-code-plugins/issues/9775)).

## [0.15.6] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.15.5] - 2026-10-28

### Changed

- The `remotes:` entry `install.mjs plan --scope remote` writes into a consumer's `lefthook.yml` now sets `refetch_frequency: 1h` instead of `24h`, so a hook fix merged to `main` reaches each clone's commits and pushes within an hour. A consumer that already committed the entry keeps `24h` until it edits the line.

## [0.15.4] - 2026-10-28

### Fixed

- A git-hook entry installed before its manifest listed an asset now reads `stale` rather than `modified` in `verify` and `plan`, so `copy` refreshes it and adds the asset without `--force`. Deleting an asset the install's stamp covers still reads `modified`.

## [0.15.3] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.15.2] - 2026-10-27

### Security

- The `--skip-unless-marker` hook launcher no longer skips a monitor because of a launch-marker directory in the shared temp folder that another local user created, or a symlink in its place: off Windows that directory counts only when it is a real directory owned by the current user, as the disk-hygiene hook script already required.

## [0.15.1] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.15.0] - 2026-10-27

### Added

- The vendored `hooks/exec-bash.mjs` launcher takes `--require-verdict`, a per-row opt-in for a blocking hook row: it names a marker file in the script's `EXEC_BASH_VERDICT_FILE`, and a script that exits 0 without writing it is denied (exit 2, one stderr line), because Windows Git Bash reports a crashed bash as exit 0 with empty output. This plugin's rows do not pass the flag, so they behave as before.

## [0.14.8] - 2026-10-26

### Changed

- hook-utils: `hook::bash_parse_segments` leaves the byte span of each here-doc body it skips in `HOOK_HEREDOC_BODIES`, along with whether its delimiter was quoted, so a guard can tell a quoted body's text from the commands around it (#8949). A here-doc delimiter word now ends at `(` or `)`, as it does in bash.

## [0.14.7] - 2026-10-26

### Added

- The git-hook installer's shared plan (`lib/git-hooks/install.mjs plan --scope shared`, plain hooks, `core.hooksPath` not yet `.githooks`) returns a `shared-entries` decision before `hooks-path`, listing what setting `core.hooksPath` would also run that this plugin did not install: `<event>.d/` markers other than its own, any `.githooks/*.pre-checks` hook, any other hook file there that is not the dispatcher, and every tracked file under `.githooks/local/` ([#7613](https://github.com/melodic-software/claude-code-plugins/issues/7613)). Setup shows the list and sets `core.hooksPath` only on the user's yes. With none present the plan is unchanged.

## [0.14.6] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.14.5] - 2026-10-25

### Fixed

- **Git hook entry:** `markdown-check.sh` starts under `sh` and starts no `bash` by name, which on Windows can be System32's WSL launcher. The vendored check lib reruns it under the first bash on `PATH` outside System32; with none, bash is a missing tool under the check-placement contract (`checks.skipmissing`, else fail for an agent and a notice for a person). The vendored installer's plain dispatcher runs an entry that starts `#!/bin/sh` with `sh` (an older copy by its own first line until it is refreshed), its lefthook and husky run lines read `sh <path>`, and it replaces a dispatcher an earlier release wrote instead of refusing it as modified. Rerun `/markdown-format:setup apply install-git-hooks` to pick it up ([#9774](https://github.com/melodic-software/claude-code-plugins/issues/9774)).

## [0.14.4] - 2026-10-24

### Changed

- The vendored git-hook installer (`lib/git-hooks/install.mjs`) accepts an optional `remote` block in `git-hooks/entries.json` and a `plan --scope remote` that returns a lefthook `remotes:` entry for it; a plugin without the block behaves as before, and `copy --scope remote` is a usage error.

## [0.14.3] - 2026-10-22

### Changed

- Synced the shared `exec-bash.mjs` launcher, which gains an opt-in `--fail-closed` flag. This plugin's hooks do not pass it, so their behavior is unchanged.

## [0.14.2] - 2026-10-20

### Added

- The bundled git-hook check library's `checks_file_text` takes `--tip` and, in pre-push mode, reads a path from the tip of the pushed range that changed it; the new `checks_regular_file` reports whether the path is a regular file in the same place.

### Fixed

- The shared git-hook check library reads the range diff with `--text`, so a tracked `-diff` attribute no longer hides a text file's added lines from a check, and drops a file whose content holds a NUL byte in its first 8000 bytes, so binary content never reaches a check as changed lines.

## [0.14.1] - 2026-10-20

### Changed

- The vendored `hook-utils.sh` comments no longer name the retired `block-hook-bypass` guard. Comment-only change; no runtime behavior changes.

### Removed

- The hook launcher no longer accepts the unused `--skip-if-all-false` flag.

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.14.0] - 2026-10-18

### Added

- Git-hook drift notices honor a decline key at any git config scope: `decline --global` declines an entry in every clone, `checks.git-hooks.declined` set true declines every entry of every plugin, and an entry's own key set to `false` in a clone opts it back in.

### Changed

- Setup links the marketplace adoption guide for what each install scope means to the user.

### Fixed

- The setup git-hook decisions reference now covers the `unsafe-path` decision and the fuller `modified` case the installer reports, and is generated from one shared source so it no longer falls behind.

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.13.1] - 2026-10-16

### Fixed

- The pre-push range reader treats an all-zero object id of any width as zero, so in a SHA-256 repository a new branch is checked from its merge-base and a deletion is skipped instead of the hook checking nothing.

## [0.13.0] - 2026-10-16

### Added

- A git pre-commit entry, `markdown-check`, that runs `markdownlint-cli2 --fix` over the staged Markdown, re-stages the rewrite, refuses a partly staged file untouched, and blocks a commit only on a finding markdownlint still reports on a line the commit adds. A staged file since deleted from the work tree is checked from the index, never rewritten or recreated, so a fixable finding on it is reported too. `/markdown-format:setup apply install-git-hooks [scope=local|shared]` registers it with lefthook, husky or plain git hooks, and `check` reports its drift.
- The pre-commit entry refuses a commit while a markdownlint config above a staged Markdown file has an unstaged edit or deletion, naming the file, since markdownlint-cli2 reads the work tree's copy and the commit holds the index's.
- The opt-in `markdown_format_end_of_turn` option: when a turn ends, the same check runs over the uncommitted changes, without rewriting, and hands its findings back, at most once per turn.
- The SessionStart probe reports a missing, stale or edited git-hook entry once per session.

### Changed

- The per-edit `PostToolUse` rows are replaced by one `PostToolBatch` row that rewrites every `.md` and `.mdc` file a batch wrote, once, and prints nothing. markdownlint findings no longer reach Claude on each edit; the pre-commit entry reports them.
- A markdownlint config that can run repository code (a `.cjs` or `.mjs` config, or one naming `customRules`, `markdownItPlugins` or `outputFormatters`) still runs only after the user approves its content state, now for the batch row and the pre-commit entry alike. The approval marker lives under the repository's git common directory (`markdown-format/trust-approvals`), no longer under `CLAUDE_PLUGIN_DATA`, so one approval covers the batch row, the end-of-turn row, an agent's commit and a person's, as powershell-format's does; markers are renamed with an `md-` prefix, so an approval made before this release must be made again. A person's commit names the marker to create; an agent commit never gets the command.
- The batch row rewrites only a file inside a git working tree (or `CLAUDE_PROJECT_DIR`). A file under `.githooks/` and a file that only a `Read` named are never rewritten.

### Removed

- The per-edit findings report, the missing-markdownlint and trust-gate notices on edit (the pre-commit entry reports the trust gate) (the session-start probe still reports a missing `markdownlint-cli2`), the telemetry envelope, and the `SessionStart` row that reset the findings digest.
- The `markdown_format_max_findings` option, which capped the per-edit report that no longer exists.

## [0.12.16] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`.
- Vendored the shared git-hook installer and check lib under `lib/git-hooks/`; nothing uses them until this plugin ships its own git-hook entries.
- The README's known-limitation note no longer names spelling's removed write mode as the other in-place Markdown rewriter; it now covers any other hook that rewrites Markdown in place.

## [0.12.15] - 2026-10-13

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

## [0.12.14] - 2026-10-11

### Changed

- **Shared `exec-bash.mjs` launcher synced; no change to this plugin's hooks.** The launcher gains `--run-if-any-set`, `--run-if-settings-mention`, `--skip-unless-marker` and `--marker-root`, which the autonomy and disk-hygiene Stop rows use to skip starting bash on a turn where their script would exit at once.

## [0.12.13] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.12.12] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.12.11] - 2026-10-07

### Changed

- **Test suite only; nothing shipped changes.** The hook test's PATH probe forces native symlinks, so under Git Bash a link fails instead of copying a PATH directory into the temp dir.

## [0.12.10] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced; no change to this plugin's hooks.** Two comments no longer cite the retired statusline tee.

## [0.12.9] - 2026-10-04

### Changed

- **Hook text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** The plugin's own finding-digest gate is replaced by the shared `hook::findings_to --delta`: an unchanged finding set on a re-edit sends nothing (it used to resend a summary line), and it is sent again after a clean run, a cap change, or compaction or `/clear`, which a new `SessionStart` `compact|clear` row handles. Findings read `markdown-format: <file> has N finding(s) (<rules>):` and each line drops markdownlint-cli2's path prefix. The rewrite goes to the user only, as `markdown-format: reformatted <file>.`. The trust-gate notice is split per channel: the user's copy keeps the `mkdir -p` approval command, and Claude's copy states the verdict without it, worded for the approvable state or for the three states with no approval route. The missing-markdownlint-cli2 notice is composed from `prerequisites.json`, with its scoped install route on the user's copy only, no "renewed every eighth skip" claim, and the probed `PATH` in the debug log only; its `degrade` text drops "edits still go through".

### Fixed

- **A subagent no longer gets "detail omitted" for findings it never saw.** The old digest was keyed per session; the shared gate keys per session, agent and file.
- **A finding keeps its own line number when its `[Context: "..."]` quotes finding-shaped text.** The path is cut before the first rule code, not the last.
- **Findings that return after a clean run are reported again.** The old digest was never cleared on a clean run, so a set that disappeared and came back matched the stale digest.

## [0.12.8] - 2026-10-04

### Changed

- The SessionStart node-notice and formatter probe rows now match `startup|resume|clear|fork`, so a compaction no longer starts them; the session and its notice latches survive a compaction, so a re-fire printed nothing (#6251).
- The shared `exec-bash.mjs` launcher copy gains the `--skip-if-all-false` and `--skip-unless-stdin-contains` flags; no row in this plugin uses them (#6252, #6253).

## [0.12.7] - 2026-10-04

### Changed

- **Shared `hook-utils.sh` synced ([#5924](https://github.com/melodic-software/claude-code-plugins/issues/5924)); no change to this plugin's hooks.**

## [0.12.6] - 2026-10-04

### Changed

- **Shared hook notice text ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)).** Skip notices from the shared hook helpers are never renewed: each tells the model once per agent and the user once per session, and says the notice will not repeat. A missing-tool notice no longer carries the hook's PATH; that goes to the debug log. The SessionStart notice for a missing hook tool goes to the user only, and names where the hook looks for it; the model hears of it at the hook's first skip. The SessionStart notice for a missing node goes to the user only, in one shorter line. The jq `degrade` text in `prerequisites.json` no longer says the skip lasts the session or that the hook says so once.

## [0.12.5] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.12.4] - 2026-10-04

### Fixed

- The hook test suite unsets an inherited `CLAUDE_PLUGIN_DATA` before it runs. A suite started from a Bash call that holds another plugin's data directory no longer writes finding digests there, and cases that exercise the digest store still set their own sandbox ([#6072](https://github.com/melodic-software/claude-code-plugins/issues/6072)).

## [0.12.3] - 2026-10-03

### Fixed

- **The `SessionStart` node-notice row no longer runs `powershell` on Linux.** It stopped at `${BASH_VERSION:+exit}`, which only bash sets; Claude Code runs hooks with `/bin/sh`, which is dash on Debian and Ubuntu (WSL included), so every session printed `powershell: not found`. The row now stops at `${PPID:+exit}`, which every POSIX shell sets.

## [0.12.2] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.12.1] - 2026-10-03

### Changed

- **Shared `hook-utils.sh` synced ([#5838](https://github.com/melodic-software/claude-code-plugins/issues/5838)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.12.0] - 2026-10-03

### Added

- A `SessionStart` hook row reports a missing `node` once per session, on both hook channels, and works on Windows without Git Bash. The notice names `/markdown-format:check` and is silenced by the plugin's kill switch. The row is shared across plugins, so a session with several of them sees one notice.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker and its `node-notice` stubs.

### Changed

- The shared hook helper has `hook::require <id>` in place of `hook::require_jq`. Its skip notice is built from the plugin's declared `prerequisites.json` entry and names `/<plugin>:check`, not `/harness-ops:prerequisites`.
- Hooks call `hook::require jq` where they called `hook::require_jq`.

## [0.11.98] - 2026-10-02

### Changed

- **Shared `exec-bash.mjs` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's hooks.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.11.97] - 2026-10-03

### Changed

- `prerequisites.json` is converted to the schema `docs/conventions/prerequisites/` owns: a `requires` list whose entries carry `id`, `kind`, `need`, `for`, `detect`, `degrade`, `install` and `check`, in place of the retired `tools` list, with a `degrade` line per entry ([#5840](https://github.com/melodic-software/claude-code-plugins/issues/5840)). The plugin now ships the shared checker, `lib/prerequisites.mjs` with its `lib/prerequisites.sh` and `lib/prerequisites.ps1` stubs, generated from the repository's canonical copy.
- The `SessionStart` row runs `lib/prerequisites.mjs probe` behind the same `--run-if-unset-or-true` kill-switch gate, and `hooks/probe-prerequisite.sh` is deleted. The notice text, its once-per-session latch shared with the per-edit hook, and its silence when the kill switch is off are unchanged; the hook test suite asserts each.
- The README no longer says `jq` is absent from `prerequisites.json`; it is declared, and the probe reports it.

## [0.11.96] - 2026-10-03

### Changed

- The shared hook library's missing-prerequisite notice says to run `/harness-ops:prerequisites` if the `harness-ops` plugin is enabled, where it said installed: an installed but disabled plugin exposes no skills, and `harness-ops` now installs disabled ([#5934](https://github.com/melodic-software/claude-code-plugins/issues/5934)).

## [0.11.95] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.11.94] - 2026-10-02

### Changed

- The shared hook helper's posture comment no longer names a fixed member count.

## [0.11.93] - 2026-10-02

### Changed

- Option titles follow the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`): `markdown_format_enabled` reads "Format and lint on edit" and
  `markdown_format_lint_gitignored` reads "Act on files git ignores", the title every plugin uses
  for that key. Its description fits 300 characters and drops the all-caps emphasis.

## [0.11.92] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.11.91] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.11.90] - 2026-10-01

### Changed

- **The `markdown-format.sh` comment beside `hook::require_jq` describes the missing-`jq` notice as once per session and agent.** The notice is shown once per session and agent and renewed every eighth skip; the comment said once per session. Shared `hooks/hook-utils.sh` resynced from the repository library (comment wording only, no behavior change).

## [0.11.89] - 2026-10-01

### Changed

- **`prerequisites.json` declares `node`.** The hooks run it, so `/claude-ops:prerequisites` now reports a missing `node` and names `/markdown-format:check`, which probes it.

## [0.11.88] - 2026-10-01

### Changed

- **`prerequisites.json` declares `jq`.** The hook skips without it, so `/claude-ops:prerequisites` and the SessionStart probe now report a missing `jq` and name `/markdown-format:check`, which probes it.

- **The SessionStart probe reports every missing tool in one hook document.** With `jq` declared beside the formatter, a host missing both used to print two JSON documents, which Claude Code cannot read as one hook result.

## [0.11.87] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` `jq` notices name `/claude-ops:prerequisites` when the claude-ops plugin is installed.** No behavior or exit-code change.

## [0.11.86] - 2026-09-30

### Changed

- **Shared library sync: `hook-utils.sh` now adds cygpath spellings of the temp root on Windows shells.** No behavior change off Windows.

## [0.11.85] - 2026-09-30

### Changed

- Test-only: the hook suites assert the telemetry envelope through the schema-driven `check_envelope` in the shared test helper `hooks/hook-test-sink.sh` instead of a transcribed field list. No behavior change.

## [0.11.84] - 2026-09-30

### Changed

- The hook and test comments scope the opt-in to the per-edit hook: a repository without a markdownlint config gets no rewrite, findings or `jq` notice, but the SessionStart probe still reports a missing `markdownlint-cli2` wherever the plugin is enabled and `markdown_format_enabled` is not `false`. Comment-only, no behavior change.

## [0.11.83] - 2026-09-29

### Changed

- **Shared library sync: `hook-utils.sh` now carries `hook::file_is_gitignored` and `hook::gitignored_out_of_scope`.** No behavior change. `rewrite-guard.sh` is no longer carried.

## [0.11.82] - 2026-09-29

### Fixed

- The setup skill's rerun caveat passes the scope `claude plugin list` reports (`user` from the home directory), per the plugin-reconfiguration convention.

## [0.11.81] - 2026-09-29

### Changed

- Test-only: the hook suites use the shared telemetry-sink test helper `hooks/hook-test-sink.sh` instead of an inline copy. No behavior change.

## [0.11.80] - 2026-09-29

### Fixed

- **Shared launcher sync: `exec-bash.mjs` finds bash on `PATH`, runs through a symlinked path, and names the hook that did not run.** A launch failure prints one stderr line naming the script.

## [0.11.79] - 2026-09-29

### Fixed

- The SessionStart prerequisite probe honors `markdown_format_enabled`: the launcher skips it when the switch is off.
- The missing-`markdownlint-cli2` notice says it is shown on the first skip and renewed every eighth, not that it latches once per session ([#4265](https://github.com/melodic-software/claude-code-plugins/issues/4265)). A test covers the 8-fire sequence.
- The setup skill passes `-s user` and cites the plugin-reconfiguration convention instead of telling the reader to copy a scope from `claude plugin list`.
- The check skill runs its own `jq` probe via Bash; the pre-computed row in the setup skill does not run under `/markdown-format:check`.

### Changed

- README: notice paragraphs are split by class, the session-start probe and `/markdown-format:check` are documented, and the reason `jq` is absent from `prerequisites.json` is stated.
- The hook comment states that `rewrite-guard.sh` is sourced only for the gitignore helper.
- README Requirements declare Node.js on `PATH`, which every hook row launches through, and the setup `check` probes it. The hook budget figures are annotated as predating the launcher and the SessionStart probe.

## [0.11.78] - 2026-09-28

### Fixed

- **The two PATH-probed trim cases pass where jq is not in `/usr/bin`.** Their fixture PATH now includes the directory of the jq on the host PATH (mise, Homebrew), so the hook reaches the notice under test instead of skipping for a missing jq. Test-only; hook behavior is unchanged.

## [0.11.77] - 2026-09-28

### Changed

- **Missing external tools surface to the session, with a model-invocable check (#4240).** A `prerequisite` notice latches once per session and keeps its install route on renewal. The session-start probe reads every tool name, check, and install line from the plugin's `prerequisites.json`. `/claude-ops:prerequisites` reads each plugin's `prerequisites.json` and does not install.

## [0.11.76] - 2026-09-28

### Fixed

- hook-utils.sh: `hook::repo_relative_path_to` trims a trailing separator and, on Windows, compares the prefix case-insensitively, then falls back to the caller's own spelling when `cygpath` sends the two sides to different trees. Telemetry `data.file` stays `src/run.sh` instead of the basename ([#4527](https://github.com/melodic-software/claude-code-plugins/issues/4527)).

## [0.11.75] - 2026-09-28

### Changed

- README: a missing-prerequisite or trust-gate notice appears in full on the first skip for each session and subagent, then as a shorter renewal on the eighth skip and every eighth after that (`HOOK_NOTICE_RENEW_EVERY`), not only once per session.
- README: what `guardrails`' `block-hook-bypass` covers of the unseen write paths now includes `python3 -c` writes that use a file-write call it recognizes, and names `perl -i`, `tee`, a standalone `cp`, and `node -e` among the forms it does not detect.

## [0.11.74] - 2026-09-28

### Changed

- The shared exec-form launcher copy exits 0 before spawning bash when `--require-true` or `--run-if-unset-or-true` says the hook has nothing to do ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). No hook row of this plugin passed either flag at the time.

## [0.11.73] - 2026-09-28

### Changed

- Hook rows that were a `bash` command line now launch as exec form: `"command": "node"` and `hooks/exec-bash.mjs`, then the same script and arguments ([#3686](https://github.com/melodic-software/claude-code-plugins/issues/3686)). `node` is the gate-legal Windows executable. The launcher finds Git Bash and never `System32\\bash.exe`. A row that needs a shell stays shell form.

## [0.11.72] - 2026-09-28

### Changed

- **The gitignore gate uses the shared `hook::gitignored_out_of_scope` helper** ([#4671](https://github.com/melodic-software/claude-code-plugins/issues/4671)). Behavior is unchanged: a gitignored Markdown file is still skipped unless `markdown_format_lint_gitignored` is `true`. The local `file_is_gitignored` copy is gone.

## [0.11.71] - 2026-09-28

### Changed

- **`markdown-format.test.sh` host-skips four PATH-shape cases on Git Bash**
  ([#3683](https://github.com/melodic-software/claude-code-plugins/issues/3683)). The suite
  probes whether `cygpath -m` rewrites a POSIX mktemp path and prints a counted
  `SKIP (host: ...)` line for the PATH-probed trim, empty-component, out-of-repo bun, and
  `~/.local/bin` preference assertions. Linux CI is unchanged.

## [0.11.70] - 2026-09-28

### Changed

- hook-utils.sh: `hook::shell_c_operand` reads a `wsl` / `wsl.exe` command word as a child shell. It hands back the command line wsl runs inside the Linux distribution (`hook::wsl_operand`), read the way wsl's own `WslClient.cpp` reads it: for the default shell, the remaining words rebuilt with the MSVCRT quoting Git Bash uses for a Windows command line; after `-e`, `--exec` or `--shell-type none`, re-quoted argv. A leading distro GUID and `~` are stripped, and wsl's `-d`, `-u`, `--cd`, `--distribution-id`, `--shell-type` and `--parent-console` operands are stepped over. A hook that re-parses a `sh -c` operand now reads past a `wsl` prefix too ([#4242](https://github.com/melodic-software/claude-code-plugins/issues/4242)).

## [0.11.69] - 2026-09-28

### Security

- **A home-level markdownlint config no longer opts in every `.md` under home.** For a file under
  no git working tree, the hook falls back to `CLAUDE_PROJECT_DIR` as the ceiling of its config
  walk. A session started in the home directory made that ceiling `~`, so a personal
  `~/.markdownlint-cli2.jsonc` opened the gate for scratch notes, evidence packets and `~/.claude`
  files, and `--fix` would rewrite them. On that fallback root only, a config at the home directory
  or above it no longer counts as an opt-in. A config below home still does, which keeps the
  unpacked-archive and vendored-copy case the fallback exists for, and a root found by git or the
  `.git` walk is unchanged ([#4246](https://github.com/melodic-software/claude-code-plugins/issues/4246)).

## [0.11.68] - 2026-09-27

### Changed

- hook-utils.sh: `hook::bash_parse_segments` splits a command in time linear in its length. It took one `${cmd:i:1}` per character, and bash measures the whole string on each of those, so a parse was quadratic: 1.27 s for a 10,000-character heredoc under en_US.UTF-8 against 84 ms now. The command is split in 4096- and 64-byte blocks under the C locale, and the caller's `LC_ALL` is put back afterwards. Every segment it reports is byte-identical to before under en_US.UTF-8, C.UTF-8 and C. The parse is also reachable as `hook::bash_parse_segments_uncached`, for a dispatcher that shares one parse across the hooks of an event ([#4528](https://github.com/melodic-software/claude-code-plugins/issues/4528)).

## [0.11.67] - 2026-09-27

### Changed

- **`setup` probes `jq` at load time.** The `command -v jq` check runs as pre-computed context, so
  `check` reads the result instead of making a Bash call. The FAIL rules are unchanged, a
  policy-disabled injection falls back to the Bash probe, and any post-remediation re-check
  still probes live.

## [0.11.66] - 2026-09-27

### Fixed

- markdown-format.sh and README: the reason for the in-script extension check no longer claims the `if` filter fails open on an unparsable payload. The hooks reference documents that fail-open for Bash input only; the check stays because the filter is best-effort. The permissions link points at code.claude.com.

### Changed

- README: documents that a clean run and every policy skip (no markdownlint config, a gitignored path, a file outside every working tree) print nothing, and that a `HOOK_TELEMETRY_SINK` envelope's `status` (`ok` or `skipped`) is how to tell them apart.
- README: documents the write paths the `Write|Edit` matcher never sees (Bash heredoc, redirect and `sed -i`, PowerShell, MCP filesystem tools), what `guardrails`' `block-hook-bypass` covers of them, and why `MultiEdit` is not in the matcher.
- README and markdown-format.sh: document the timeout tail. `--fix` rewrites in place before the hook reports, so a cancel at the 15-second `timeout` between the two leaves a rewrite undisclosed.

## [0.11.65] - 2026-09-27

### Fixed

- **setup:** the reconfigure scope caveat now gives the measured reason to pass the scope
  `claude plugin list` reports: a rerun at another scope adds a second install record there and
  enables the plugin at that scope, while the value itself always lands in user settings. It no
  longer says the write lands at a scope that does not load. The advice is unchanged.
  It also says a rejected `--config` value prints a warning yet exits 0, so read the output.

## [0.11.64] - 2026-09-24

### Changed

- hooks.json: the two PostToolUse rows run `exec bash "${CLAUDE_PLUGIN_ROOT}"/hooks/markdown-format.sh` instead of `bash ...`, so a `sh -c` wrapper replaces itself with bash instead of forking it: one process fewer per call where Claude Code runs the row through `sh` (Linux, macOS). Under a bash wrapper nothing changes.
- hook-utils.sh: `hook::_fast_fields` also answers a `.key` or `.key.sub` filter followed by `// false | tostring` without jq: an absent or null value gives `false`, a boolean gives `true` or `false`, a string itself. Same values as jq's; a number, array or object still goes to jq.
- hook-utils.sh: the builtin JSON parse (`hook::_fast_file_path_to`, `hook::_fast_fields`, `hook::json_compact_to`) runs in the C locale and puts the caller's `LC_ALL` back afterwards. Under a UTF-8 locale bash split and scanned the payload one multibyte character at a time, and the cost grew faster than the payload; under C it is a byte walk. Every answer is still proven equal to jq's or handed to jq. A raw C1 character (U+0080 to U+009F) in a string is now proven by the builtin parse instead of sent to jq.
- hook-utils.sh: `hook::buffer_stdin_to` validates an object payload that the builtin JSON skeleton accepts without spawning `jq -e .`; any other payload still goes to jq.
- hook-utils.sh: `hook::begin` reads the file path from the payload it already buffered, through the new `hook::read_file_path_to`, instead of piping it through a capture subshell to `hook::read_file_path`, and takes the raw path with the new `hook::raw_file_path_to`. `hook::read_file_path` and `hook::raw_file_path` keep their print forms.
- hook-utils.sh: `hook::repo_relative_path_to` looks for `cygpath` only on a Windows bash (`OSTYPE` msys, cygwin or win32). Elsewhere the lookup always missed and probed every `PATH` directory, which on WSL includes the `/mnt/c` entries. Windows behavior is unchanged.
- hook-utils.sh: `hook::read_file_path_uncached_to` and `hook::repo_root_uncached_to` name the bodies behind `hook::read_file_path_to` and `hook::repo_root_to`, for a dispatcher that caches in front of them.
- hook-utils.sh: on Linux, `hook::physical_path_to` and `hook::_physical_prime` read a physical path with `cd -P` in one subshell (the new `hook::_physical_builtin_to`) instead of starting `realpath`, when every path is absolute and is an existing directory or an existing file that is not a symlink. Any other path, and every path on Git Bash and macOS, still goes to realpath. The answer is realpath's.
- hook-utils.sh: the builtin JSON skeleton finds a raw control byte and an invalid escape with one regex search each instead of glob scans and escape deletions, and the key walks in `hook::_fast_file_path_to` and `hook::_fast_fields` take a key's text from its split part when no escape was rewritten in it, instead of slicing the whole payload for every short string. Same verdicts and values; a large payload parses in about half the time.
- hook-utils.sh: the builtin JSON skeleton checks the grammar with a few whole-string rewrites instead of one regex match per token, and looks for an invalid escape and a raw control byte with one search over the whole payload instead of one per string. Same verdicts; a small hook payload parses in about a fifth of the time. A payload whose structure outside strings runs past 8192 characters now goes to jq instead of through the builtin walk.
- markdown-format.sh: `cygpath` is looked up only on a Windows bash (`OSTYPE` msys, cygwin or win32) when the missing-markdownlint notice compares `PATH` entries with `HOME`, and the trust gate tests for a drive-letter data path before looking it up. Elsewhere the lookup always missed and probed every `PATH` directory, once per `PATH` entry. Windows behavior is unchanged.

## [0.11.63] - 2026-09-24

### Fixed

- `hooks/markdown-format.test.sh`: `run_hook_env` feeds the hook its payload through a here-string instead of a pipe. On the kill-switch case the hook exits before reading stdin. A `printf` still writing then failed on the closed pipe, and `pipefail` failed the case intermittently (#4458). Test only; nothing the plugin ships changes.

## [0.11.62] - 2026-09-24

### Changed

- Hook registrations run `hooks/markdown-format.sh` through `bash`, so each fire no longer execs
  `/usr/bin/env` (the `#!/usr/bin/env bash` shebang) before bash. Hook behavior is unchanged
  (#4442).

## [0.11.61] - 2026-09-23

### Fixed

- hook-utils.sh: `hook::under_temp_root` normalizes its target the way it already normalized its candidates, on Windows Git Bash hosts only. A target spelled `/c/...` was compared against candidates spelled `C:/...` and never matched, so a caller passing the Git Bash drive spelling never saw a path as under the host temp tree. POSIX hosts are unchanged: a `\` there is a filename byte, not a separator, and is not folded. No behavior change in this plugin's hooks: they reach this function through `hook::read_file_path`, whose target is already normalized; the shared library is re-synced.

## [0.11.60] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.11.59]

### Changed

- hook-utils.sh: `hook::jq_fields` answers a well-formed payload's plain-string fields with the library's builtin JSON parser and spawns jq only for a shape it cannot prove (a NUL escape, a duplicate key, a non-string value), so a hook that reads `.tool_input.command` and `.tool_name` from an ordinary payload spawns nothing; `hook::jq_fields_uncached` names the same body for a dispatcher that caches in front of it; `hook::emit_document` is the one function every stdout document goes through; `hook::extract_bash_subject_to` is the in-shell form of the telemetry subject. Every hook's decision is unchanged: the builtin answer is proven equal to jq's, or jq runs.
- hook-utils.sh: the builtin field parser is gated on Bash 4.0, the floor its associative-array index needs. A 3.2 shell (what macOS ships, and the floor these hooks document support for) goes straight to jq instead of failing `local -A` on every `hook::jq_fields` call.
- hook-utils.sh: the builtin field parser skips a string body without decoding it only past six times the longest REQUESTED key name, the width of `\uXXXX` per identifier character, rather than past a fixed 60 bytes. A requested key longer than 60 characters is no longer proven absent while it is present, and a key of 11 or more characters spelled entirely with `\u` escapes is still recognized.

## [0.11.58]

### Changed

- The formatter and lint hook suites fold run_hook onto run_hook_env, drop a dead tool-probe guard line, and extract their repeated jq context reads and trace counts into small helpers; the statusline suites share one run_env; stale narration is trimmed from four hook comments. Every suite's output is byte-identical apart from timings, and the context-zone twins stay identical.

## [0.11.57]

### Changed

- The markdown-format hook uses the shared hook-utils git-tree and dirname helpers instead of local copies, its suite and the powershell-format suite route repeated invocations through shared runners, and the mcp-tools discover, mutation-testing suppression-lint, and playwright update scripts fold duplicated blocks into helpers, with identical output.

## [0.11.56]

### Changed

- Refreshes this plugin's vendored copy of the shared shell library from the marketplace's canonical lib/ source after a behavior-preserving simplification: hook-utils.sh folds two identical path-probe guards into one and shares the orphaned-redirect handling across the bash segment parser; index-regen.sh folds two identical frontmatter skip guards; resolve-convention-pattern.sh drops a redundant quote-match clause. Parser output, hook JSON, and every resolver result are byte-identical before and after.

## [0.11.55]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.11.54]

### Changed

- **Options reference drops its em dashes.** The generated How-to-set-these block is rewritten by `scripts/sync-plugin-options-docs.py`, which is the fix site: its output is regenerated, never hand-edited. The block no longer needs the ignore marker that exempted it from the repository's em-dash gate, so that marker is gone as well.

- **Manifest description drops its em dashes.** Wording only; the plugin's behavior, options, and defaults are unchanged. The description renders into `docs/CATALOG.md`, which the repository's em-dash gate reads.
- **The plugin's prose drops its em dashes.** This changelog and `skills/setup/SKILL.md` were rewritten. Wording only, with no change to any hook, handler, option, or default. Every `## [x.y.z]` heading is byte-identical, so each release still parses. The released sections corrected in place are 0.11.43, 0.11.41, 0.11.35, 0.11.27, 0.11.26, 0.11.24, 0.11.23, 0.11.22, 0.11.21, 0.11.18, 0.11.17, 0.11.8, 0.11.7, 0.11.5, 0.11.4, 0.11.3, 0.11.2, 0.11.1, 0.11.0, 0.10.1, 0.10.0, 0.9.1, 0.9.0, 0.8.6, 0.8.5, 0.8.4, 0.8.3, 0.8.2, 0.8.1, 0.8.0, 0.7.1, 0.7.0, 0.6.5, 0.6.4, 0.6.3, 0.6.2, 0.6.1, 0.6.0, 0.5.0, 0.4.0, and 0.3.0: their wording changed, their facts did not.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md` and every `skills/*/SKILL.md`, so a reintroduced em dash fails a lane rather than waiting for the next audit.

## [0.11.53]

### Fixed

- **Two `jq` processes were spawned per diagnostic-producing edit to build a
  findings document nothing read.** The guard that skips the findings encode
  when no telemetry sink is configured was missing here. The encode now sits
  behind the shared library's own guard, so it cannot be omitted.

### Changed

- **The hook's exit arms go through the shared `hook::finish`**, which takes
  the rewrite guard's disclosure, emits telemetry with the arm's verdict,
  emits exactly one channels document and exits, instead of each arm spelling
  that sequence itself.
- **The `markdownlint` config walk goes through `hook::walk_up_to`.** The
  gate's behavior is unchanged: it already refused to walk without a resolved
  ceiling, and the requirement now lives in the walk's own contract rather
  than in this hook.

This hook stays outside the shared formatter engine on purpose: it derives its
disclosure from the tool's own report rather than from an exit-code map.

## [0.11.52]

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

## [0.11.51]

### Changed

- **The always-on Write/Edit hook drops leftover helper-capture and
  dirname forks on the root-resolution path.** `resolve_repo_root_to`
  writes in-process via `repo_root_to`; the jq-absent opt-in probe and
  membership dirname use parameter expansion; `repo_relative_path_to`
  writes telemetry `FILE_REL` in-process. Physical `pwd -P` containment
  and config discovery stay, because those walks compare resolved
  spellings. GNU Bash runs command substitution in a subshell even for builtins
  (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). Cygwin's fork is a
  non-copy-on-write Win32 CreateProcess (Cygwin User's Guide, Process
  Creation). The markdownlint-cli2 exec is unchanged.

## [0.11.50]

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

## [0.11.49]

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

## [0.11.48]

### Changed

- **The hook captures stdin with `hook::buffer_stdin_to`.** GNU Bash forks
  a subshell for `INPUT=$(hook::buffer_stdin)` even when the body is only
  builtins (Command Substitution, Bash Reference Manual;
  https://mywiki.wooledge.org/CommandSubstitution). On Windows Git Bash
  that fork is a process. The `_to` form writes the payload in-process
  with `printf -v`. Synced `hooks/hook-utils.sh` also fuses an optional
  JSON completeness check with field extraction so a caller that was about
  to run `jq` twice spends one process. What the hook checks is unchanged.

## [0.11.47]

### Changed

- The hook's jq-free extraction comment writes its example Windows path as `<drive>:\repos\...`.
  The org machine-specific-path detector reads a literal checkout path as a leaked machine path
  whatever the surrounding prose says, and the placeholder carries the same meaning.

## [0.11.46]

### Changed

- **Telemetry envelope at contract 1.1: the session id rides on the spine.**
  The synced `hooks/hook-utils.sh` copies the payload's `session_id`,
  `prompt_id`, `tool_use_id` and `agent_id` from the buffered `INPUT` onto
  every envelope this plugin's hook emits, each only when present as a plain
  id, so the claude-ops per-session report lists this hook with no change to
  the hook itself (#3758). `schema_version` reads `1.1`; no hook behavior
  changes.

## [0.11.45]

### Added

- **Telemetry `data.changed`.** The envelope's `data` carries `changed: true|false`
  on every run that reached the fix pass: true when markdownlint-cli2 reported
  fixes written (its "Attempted: N fixes" line, the same signal that already
  drives the user-channel disclosure), false when it reported none. The key is
  omitted on a skip arm, where no fix pass ran. This is what fills the
  per-session observability report's "Rewrote" block (#3755).
  `docs/conventions/hook-telemetry/data/markdown-format.schema.json` gains the
  optional key, and the suite pins it on a fixing run and a no-op run.

## [0.11.44]

### Changed

- **`hooks/markdown-format.sh` reads its kill switch before sourcing the library.**
  `markdown_format_enabled` was read through `hook::check_enabled`, which only
  exists once the 2,766-line `hook-utils.sh` is sourced, so a DISABLED hook
  parsed the whole library before learning it had nothing to do. The predicate
  is now inlined above the `source` line, in the one shape
  `scripts/check-killswitch-hoist.sh` pins to `hook::is_enabled` (the gate
  scans PostToolUse rows from this change on, so the order cannot drift back).
  Measured on the Linux CI host on three standalone hooks of this shape, N = 15:
  the disabled path drops from 6.1 to 6.5 ms to 3.1 to 3.2 ms against a 1.8 ms
  spawn floor, so a consumer who turns the hook off stops paying for the
  library. Enabled behavior is unchanged.

## [0.11.43]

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

## [0.11.42]

### Added

- **`hooks/hooks.json` carries a top-level `description`.** The hooks reference
  documents the field as optional, and every hook set in this marketplace omitted
  it; it is the surface an operator reads when deciding what a plugin does to
  their session. One line naming what this plugin's hook set does. (#3719)

## [0.11.41]

### Changed

- **A dead `MDLINT=()` default removed from the hook.** All three arms of the linter-resolution
  chain either assign the array or exit, so the empty initializer was never read. No probe order,
  notice, remediation string or exit code changed.
- **What was reverted, and why it is worth recording**: a `DIGEST_FILE=""` default removed in the
  same pass was put back. With the digest write forced to fail, the status leaving the block goes
  0 to 1 and the variable is left unset rather than empty, so the default is required. The
  same file already treats a structurally identical defensive default that way.

## [0.11.40]

### Changed

- **README carries the hook budget accounting rows.** The measured 41.6 to 32.0 spawn-equivalents
  of 0.11.38, the `if`-row skip for non-Markdown files and the residual now sit under Requirements,
  per the hook-budget convention's rule 1. Documentation only.

## [0.11.39]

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

## [0.11.38]

### Changed

- **A clean Markdown edit costs 23 percent less.** Seven of twenty-one
  processes are gone: six `dirname` calls and one `basename` are parameter
  expansions, including inside the config-discovery walk and the risky-config
  walk, whose exec count grew with the edited file's depth below the repository
  root. Measured 41.6 to 32.0 spawn-equivalents on a Windows Git Bash host,
  twelve interleaved trials against an interleaved `bash -c :` floor; forks fall
  33 to 29 over the same run, and a command substitution costs about half a
  spawn here, so they are counted beside the execs. The README's accounting
  section carries the method and the residual.
- The suite gains a traced case pinning the benign path's shape on a clean
  Markdown file two directories below the repository root, so a walk that
  shelled out again would fail it: no `dirname`, no `basename`, and a ceiling of
  four external processes spawned by the hook's own code, allowlisted to
  `markdownlint-cli2`, `git` and `grep`. The ceiling is portable because the
  trace attributes each command to the function frame it ran in, so the shared
  `hook::` path resolver's host-dependent `realpath` and `cygpath` calls sit
  outside the count.
- The directory strips that replaced `dirname` answer `/` for a file directly
  under the filesystem root, as `dirname` did, both for the hook's own file
  directory and for the start of the config-discovery walk. Without the guard
  the strip left an empty string: the repo-root resolver read it as `.`, the
  hook process CWD, and the walk's `cd` rejected it as a null directory, so a
  root config could not opt such a file in. The suite gains two white-box
  cases, because no CI host can create a root-level file: one runs the hook's
  own directory lines against such a path, and one calls the lifted walk on it
  and asserts the walk anchors on `/`.

## [0.11.37]

### Changed

- **Options reference cites the plugin-reconfiguration convention.** The generated
  How-to-set-these block no longer restates the 2.1.240 verified-version record.

## [0.11.36]

### Changed

- **setup:** cite the plugin-reconfiguration convention for the native
  `/plugin configure` / headless `--config` path instead of restating the
  verified-version record inline.

## [0.11.35]

### Changed

- **Two inert leftovers removed.** `hooks/markdown-format.sh` drops two
  `hook::ctx_reset` calls (this hook never uses the ctx accumulator: no
  `ctx_append`/`ctx_flush`, and its emit path never reads the buffer);
  `hooks/markdown-format.test.sh` drops a three-line `for … do :; done` loop
  whose body was a no-op. Suite 161/161; deliberate deletion, not a silent
  revert.

## [0.11.34]

### Fixed

- **Telemetry `data.file` can no longer leak an absolute path (#1133).** The
  hand-copied `FILE_REL` block is replaced by `hook::repo_relative_path` in the
  shared `hooks/hook-utils.sh`, which carries the degrade eight of the twelve
  copies lacked: a path the repo-root prefix strip could not make relative
  (mount or symlink mismatch, cygpath disagreement) now comes back as its
  basename instead of an absolute path embedding the developer's username.
  `FILE_REL` reaches only the telemetry payload here, never the markdownlint
  invocation, so the lint target is unaffected. Copies stay byte-identical via
  `scripts/sync-hook-utils.sh`.

## [0.11.33]

### Changed

- **Shared `hook-utils.sh` comment cleanup.** Comment-only sync from `lib/hook-utils.sh`: history-narration comments rewritten as present-tense rules; no behavior change.

## [0.11.32]

### Changed

- **Options-reference regeneration.** `scripts/sync-plugin-options-docs.py` dropped the
  phrase `in order to` from its shared options template, per the repo's own
  write-for-humans style rule that the phrase is just `to`. The generated options
  block in `README.md` regenerated with the shorter wording; no other change.

## [0.11.31]

### Changed

- **Instruction-surface de-slop (#2891, markdown-format cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change. The generated options block is ignore-fenced because
  `scripts/sync-plugin-options-docs.py` still emits em dashes from its shared template.

## [0.11.30]

### Fixed

- **Vendored `hook-utils.sh` skip latch (#3128).** The shared notice latch now
  keys on session and agent (a subagent gets its own first notice), stores a
  skip count in the marker (independent of `HOOK_TELEMETRY_SINK`), and emits a
  one-line re-notice every 8 skips instead of going silent after the first.
  The first `PATH probed:` dump omits other plugins' bin dirs. Copies stay
  byte-identical via `scripts/sync-hook-utils.sh`.

## [0.11.29]

### Changed

- **PATH-probe dump trims plugin-bin directories (#3134).** The missing-tool
  notice still prints `PATH probed:` so a miss is checkable, but Claude Code
  plugin-bin entries (dozens per session, previously ~4,570 bytes/channel)
  collapse to a count. Plausible user/repo directories stay listed. Empty PATH
  components (cwd) are preserved as `.` rather than dropped. Unblocks a
  short re-notice for the shared skip-latch work.

## [0.11.28]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).
- **README:** deduplicated the hand-written option-scoping preamble against the
  generated options block, which already states both facts (#2698).

## [0.11.27]

### Fixed

- **Trust gate: the escape tier missed every escape but `\uXXXX`, and skipped
  `.yaml` entirely (#3110).** Tier two exists to catch a declarative config
  whose raw text can differ from what markdownlint decodes and loads. It
  enumerated `\uXXXX` for `.jsonc` and `\x`/`\u`/`\U` for `.yaml`, so a module
  value spelled `".\/rules\/local.cjs"`, where JSON's `\/` decodes to a plain
  `/`, passed the tier and earned an approval pinned to the raw spelling
  rather than the path actually loaded; `.yaml` was never scanned for quoted
  escapes at all. The test is now any backslash inside a double-quoted scalar,
  in both grammars: enumerating escapes is the unbounded shape that kept
  reopening the specifier findings, and the property that matters is only
  whether the scanned text can differ from the decoded text. The YAML
  escaped-line-join and `!!` tag tests are unchanged. New `.jsonc` and `.yaml`
  fixtures cover it, each verified to fail against the previous predicate.

## [0.11.26]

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

## [0.11.25]

### Changed

- **Fixture-building tests clear inherited git environment (#2872).** Suites
  that build a git fixture now unset `GIT_DIR`, `GIT_WORK_TREE`, and
  `GIT_CONFIG` so an inherited environment cannot write the fixture identity
  into the caller's repository. Test-only; no plugin behavior change.

## [0.11.24]

### Fixed

- **Do not launch the PostToolUse hook on non-Markdown Writes (#2867).** The
  script is advisory and has no non-zero exit path, but Claude Code still
  recorded `PostToolUse:Write` as `hook_non_blocking_error` with
  `Failed with non-blocking status code: No stderr output`, the official exit-code
  semantics for a canceled or non-zero hook with empty stdout/stderr
  ([hooks reference](https://docs.claude.com/en/docs/claude-code/hooks),
  fetched 2026-08-21). The failing invocation was a `.txt` Write: the matcher
  `Write|Edit` launched the process, and the script never reached its
  applicability `exit 0` (timeout/cancel and a failed Git Bash spawn both
  produce that exact no-stderr record). `hooks.json` now carries two handlers
  with `if: Edit(*.md)` and `if: Edit(*.mdc)`, plus explicit `shell: bash` so
  Windows does not fall through to PowerShell, which cannot run a `.sh` handler.
  Edit path rules cover Write; a `Write(*.md)` rule is never consulted
  ([permissions](https://docs.claude.com/en/docs/claude-code/permissions),
  fetched 2026-08-21). The in-script
  extension check remains defense in depth. Advisory/fail-open semantics are
  unchanged.

## [0.11.23]

### Fixed

- **Out-of-repo missing-tool notice no longer recommends `npm i -D` (#2868).** The skip
  notice still prints `PATH probed:` and still points at a repo-local
  `npm i -D markdownlint-cli2` when that command has a place to land: a git working
  tree, or a `package.json` between the file and `REPO_ROOT` (an unpacked / non-git
  Node project). A scratch dir with neither is not a repo-local install target; the
  notice says so and names a durable user-scope directory already on the probed PATH:
  only `~/.bun/bin`, `~/.local/bin`, or `~/bin`, never a generic `$HOME/…` fallback
  (version-manager install/shim trees are not durable). When the chosen target is
  exactly bun's default `globalBinDir` (`~/.bun/bin`;
  [bunfig `install.globalBinDir`](https://bun.com/docs/runtime/bunfig), fetched
  2026-08-21) it also names `bun install --global markdownlint-cli2`. The official
  markdownlint-cli2 global form
  [`npm install markdownlint-cli2 --global`](https://github.com/DavidAnson/markdownlint-cli2#install)
  (fetched 2026-08-21) is documented here only; the notice never cites it, because
  an fnm/nvm `npm i -g` is the #2748 failure mode.

## [0.11.22]

### Fixed

- **The duplicate-heading probe in `markdown-format.test.sh` no longer depends on ERE intervals.**
  Its awk heading match used `#{1,6}`, which mawk 1.3.3 does not implement. It matches the braces
  as literal text, so the probe would stop recognizing headings and the MD024 assertion would pass
  vacuously rather than fail loudly. Rewritten as one hash plus five optional ones: same ATX bound
  (1–6 hashes, 7 rejected), verified in both directions under mawk 1.3.4. Not broken on any mawk
  shipping today. This closes the latent 1.3.3 case found while fixing the same class in
  `skill-quality`'s check 21 (#3005).

## [0.11.21]

### Changed

- Sync `hook-utils.sh` from `lib/`: two header-echo comments removed in
  `hook::emit_telemetry` (comment-only; no behavior change).

## [0.11.20]

### Changed

- Behavior-preserving simplifications from the repository-wide batch-simplify pass:
  duplicated helpers folded, dead code and redundant constructs removed, no functional
  change. Every group was verified by a fresh-context verifier agent against the
  plugin's own test suite.

## [0.11.19]

### Fixed

- **Walk monorepo workspace `node_modules/.bin` for markdownlint-cli2 (#2732).** Previously only the repo root's `.bin` was probed; packages under
  `packages/*/node_modules/.bin` are now found by walking from the edited file up to
  `$REPO_ROOT`, keeping the per-directory symlink-containment check.

## [0.11.18]

### Fixed

- **Missing-tool notice: latch wording + probed-PATH diagnostic (#2740).** 0.11.17 already dropped
  the "Install it explicitly" misdirection, but the notice still understated the latch: only the
  notice itself latches (`skip-notices/` via `hook::notice_once`); the binary probe re-runs on every
  Markdown edit and recovers mid-session when the tool becomes resolvable. The notice now says
  "skipped for this edit", names that there is no skip latch, and appends a one-line
  `PATH probed: …` diagnostic so a PATH-layer miss (cloud harness / nvm prefix) is diagnosable
  without guessing. Deliberately does **not** widen the probe into nvm layout guesses. That is an
  environment/bootstrap fix (#2739 / #2748), not a hook-side search expansion.

## [0.11.17]

### Changed

- **Skip notice no longer claims session-long semantics or misdirects the fix.** A plugin-quality
  audit root-caused a cloud-session outage: hook processes inherit Claude Code's own environment
  (per the hooks reference), not the interactive shell's profile, so an nvm-provisioned global
  markdownlint-cli2 was visible to the Bash tool but invisible to every hook probe, while the old
  notice said "skipped for this session. Install it explicitly", implying a cached negative (none
  exists; the probe re-runs per edit and recovers silently) and telling the user to redo an install
  they had already done. The notice now states the re-check semantics and the environment
  inheritance, and points at a repo-local `npm i -D` install as the reliable route (the
  `node_modules/.bin` probe is filesystem-based and PATH-independent). Known residual, recorded:
  `resolve_repo_markdownlint` checks only the repo root's `node_modules/.bin`, so monorepo
  workspace-level installs are still invisible; sibling formatters that probe `command -v` share
  the PATH-layer failure mode (fleet-wide sweep candidate).

## [0.11.16]

### Changed

- **Docs:** actionable `/plugin configure` guidance now uses the marketplace-qualified form
  (`<plugin>@<marketplace>`; generated option blocks use `@<marketplace>`) per
  `docs/extensibility-contract-smoke-tests.md`
  Test E (#1360). Targetless references to the flow stay unqualified.

## [0.11.15]

### Fixed

- **hook-utils:** distinguish unresolved `physical_path`/`repo_root` answers and honor unquoted `#` in `bash_parse_segments` (#1487).

## [0.11.14]

### Fixed

- **hook-utils:** scope `read_file_path` to git worktrees when project dir unset (#1091).

## [0.11.13]

### Changed

- **Synced `hook-utils.sh`:** write `emit_telemetry`'s `data` payload to a temp file instead of passing it via `--argjson`, so payloads above the Windows command-line cap are not dropped (#1595).

## [0.11.12]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811); widen the valueless-short peel set and keep `-h` value-taking.

## [0.11.11]

### Changed

- **Synced `hook-utils.sh`:** peel sudo clustered short options for chdir resolution (#1811).

## [0.11.10]

### Changed

- **Synced `hook-utils.sh`:** refuse sub-minimum `stdin_read_timeout` values (#1883).

## [0.11.9]

### Changed

- **Synced `hook-utils.sh`:** `hook::jq_fields` returns 2 when jq is present but cannot parse the payload (#2157).

## [0.11.8]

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

## [0.11.7]

### Fixed

- **Two no-git cases 0.11.1 left open: a file below the root with no `CLAUDE_PROJECT_DIR`, and the
  opt-in pre-check.** 0.11.1 resolved the root from `CLAUDE_PROJECT_DIR` when the git probe could not
  answer. That covers an anchored session, but not the configuration the fix is about: the
  working-tree membership scope is gated on `CLAUDE_PROJECT_DIR` being **unset**, and the no-git
  regression fixture runs unset, so a root read off that variable cannot serve it, and a nested
  `.md` on a git-less host with no harness anchor was still skipped silently. The opt-in
  **pre-check**, which runs before `jq` exists, still resolved its root the old way as well: with
  `git` and `jq` both absent, a nested file made it read a repository that had opted in as one that
  never did, swallowing the `jq` notice it was owed.

  The root is now resolved from the filesystem when git cannot answer, by the walk git's own
  discovery performs: upward from the edited file for a `.git` entry, accepted as a directory for an
  ordinary clone or as a **file** for a linked worktree or submodule
  ([gitrepository-layout](https://git-scm.com/docs/gitrepository-layout)). git's answer is returned
  untouched whenever git produced one, so a host that has git is unaffected. `CLAUDE_PROJECT_DIR`
  remains below that as the last resort, for a project that is no working tree at all, such as an
  unpacked archive or a vendored copy, and only ever as the walk's terminator, never to widen
  scope, so the fail-closed reasoning in `markdownlint_config_discoverable` is unchanged. When nothing resolves,
  the previous hint stands, which keeps 0.11.1's out-of-tree bound true.

- **An escaping symlink can no longer hand its out-of-tree target to `--fix` on a git-less host.**
  Resolving the root from the filesystem makes discovery SUCCEED where it previously failed, and
  success is what puts a file in front of `--fix`, so for an in-repository symlink whose target
  lives outside the tree, the repository's own config opened the gate and the linter followed the
  link and rewrote a file outside the repository. Without git this scope could not ask
  `in_git_working_tree` anything, so containment went unchecked entirely; a symlink is precisely the
  shape whose lexical parent (inside the repository) and physical parent (outside it) disagree.

  Containment is now decided from the filesystem when git cannot answer, instead of being skipped.
  The check runs only where the physical path differs from the lexical one, which for an ordinary
  file it never does, so a git-less repository lints exactly as before; an undecidable *git* verdict
  still lints, while an escape the filesystem can prove does not. Both operands are canonicalized
  through `cd … && pwd -P`, the spelling `markdownlint_config_discoverable` and `CONFIG_ROOT` already
  compare in: `hook::physical_path` resolves via `realpath`, which leaves `/tmp` as `/tmp` where
  `pwd -P` resolves it to the underlying directory, so comparing one against the other would be a
  spelling mismatch rather than a containment answer.

  The root-level form of the same escape was reachable before this release too: there the old
  resolution already returned the repository root, so discovery already succeeded. It is closed by
  the same check.

  This also retires the `"$REPO_ROOT" == "$(dirname "$FILE")"` guard, which was true only for a file
  at the repository root: it spawned a second `git rev-parse` there wherever the payload's path
  spelling matched git's own, and was false for every nested file, which is why 0.11.1's test file
  records that the guard's inertness could not be made behaviorally observable. There is no longer
  an untestable branch to observe.

## [0.11.6]

### Changed

- **Carries the shared hook library's new `hook::is_enabled` predicate.** `hook::check_enabled`
  exits the process when a plugin is gated off, which is correct for a hook but wrong for a
  caller that must keep running afterward. The resolution is now also available as a predicate
  that returns instead of exiting. No behavior of this plugin changes; the version moves so
  consumers receive the updated library.

## [0.11.5]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `hooks/markdown-format.sh`: shell-form hook commands rejecting `${user_config.*}`
    substitution, and every option still being exported to hook processes as
    `CLAUDE_PLUGIN_OPTION_<KEY>` (plugins reference, "User configuration"). The quoted rationale
    sentence is unchanged word for word.

## [0.11.4]

### Fixed

- **Shared `hook-utils.sh`: `hook::jq_fields` now REPORTS a NUL byte in a payload value
  (#2122).** 0.11.2 stopped a NUL from failing the helper's cardinality check, by stripping every
  NUL out of each value. That keeps the helper working, but stripping also silently rewrites the
  value: `--no-verify<NUL>x` arrives as `--no-verifyx`. A caller that owns a block/allow
  verdict then cannot tell a clean payload from one that carried a NUL, and matches against a token
  the payload never held contiguously. The fact is now reported in a new `HOOK_JQ_FIELDS_NUL` global,
  set on EVERY call including every failure path, so such a caller can fail closed on its own terms.
  It is computed from the values as the payload carried them, BEFORE the strip; strip first and the
  flag would read "0" on every payload. Values themselves are unchanged, still stripped, so a
  scanning caller still sees everything after the NUL. This plugin's own hooks do not consult the
  new global, so their behavior is unchanged. Synced from `lib/hook-utils.sh`.

## [0.11.3]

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

## [0.11.2]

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

## [0.11.1]

### Fixed

- **A host without `git` no longer looks like "this file is outside every repository".** The
  working-tree membership scope added in 0.6.3 (#1030) skips a `.md` edited while
  `CLAUDE_PROJECT_DIR` is unset and the file sits outside any git working tree. Its probe,
  `git rev-parse --show-toplevel`, fails identically when git is not installed at all, so on a
  POSIX host without git the hook skipped **every** Markdown edit, including files inside a
  repository that carries a markdownlint config, with `jq` and `markdownlint-cli2` both present.
  The skip was silent and repo-wide, and git has never been a documented prerequisite of this hook:
  the README "Requirements" section lists Bash, `jq` and `markdownlint-cli2`, the setup skill checks
  those, and `hook::repo_root` has always tolerated git being unavailable by falling back to the
  file's own directory.

  The membership skip is now gated on git being available, so an undecidable verdict lints rather
  than skips, the same direction the gitignore scope already documents for the same input ("no
  `git` on `PATH`, no working tree, `git check-ignore` erroring → the hook lints"). The scope itself
  is unchanged wherever git can answer: an out-of-tree scratch file is still skipped, an inherited
  `GIT_DIR`/`GIT_WORK_TREE` still cannot admit one, and the fail-closed symlink-escape check ahead
  of it is untouched. Exposure of the fail-open is bounded by the consumer opt-in gate rather than
  by this scope: without git, `hook::repo_root` falls back to the edited file's own directory, so
  config discovery searches that single directory. A scratch `/tmp/comment-body.md` still does not
  lint unless `/tmp` itself carries a markdownlint config.

- **A nested `.md` now reaches the repository's markdownlint config when `git` is absent.** Gating
  the membership skip was not sufficient on its own: config discovery walks UP from the edited file
  and stops at `hook::repo_root`, which without git returns the hint it was given, the file's own
  directory. Root and start were therefore the same directory, the walk terminated immediately, and
  a repository whose markdownlint config sits at its root stopped linting everything below the root.
  That is the ordinary docs layout, so the case the membership gate was meant to restore stayed
  broken for most files in it.

  `CLAUDE_PROJECT_DIR` answers the same question without git, so it is now preferred as the walk's
  terminator when the git probe cannot resolve a working-tree top. It is used ONLY as the
  terminator, never to widen scope: discovery still starts at the file and still stops at a root,
  so the fail-closed reasoning in `markdownlint_config_discoverable` is unchanged. The capability is
  probed by running `git rev-parse --show-toplevel` rather than by testing `command -v git`, which
  answers yes for a shell function, a PATH stub, or a real binary standing in a directory that is no
  repository, every case where the fallback still applies.

## [0.11.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.10.1]

### Changed

- **Conduct-coaching prose trimmed from the hook's injected reports (#2021, remediation line 3).**
  The hook-surface classification pass marked markdown-format a hybrid whose only ablatable surface
  is the behavioral coaching text riding on its reports. Two strings are trimmed: the delta-gate
  repeat line drops its "a rule firing in bulk is configured away once in this repository's
  markdownlint config" lecture (now just the fact: unchanged from the previous run, detail
  omitted), and the truncation hint shrinks to a terse `(cap: markdown_format_max_findings)`
  pointer instead of instructing what to raise or configure. Everything policy-class is untouched:
  the deterministic `--fix` transform, the markdownlint finding relay (counts, rule histogram,
  per-finding lines), the rewrite disclosure on both channels, and the fail-closed code-execution
  trust gate on `.cjs`/`.mjs` configuration.

## [0.10.0]

### Added

- **A gitignored file is neither rewritten nor reported on.** The 0.9.0 config gate (#1809)
  spared repositories that carry no markdownlint config, but a repository that HAS
  one still had its gitignored scratch tier formatted and linted on every edit. One reported
  session took ~35,000 characters of MD013 findings on `.work/**` working notes that are deleted
  at the end of the task and never reviewed. The hook now asks `git check-ignore` and skips such
  a file before invoking `markdownlint-cli2`, so the rewrite and the report both stop. That is
  git's full exclude machinery, not `.gitignore` alone: every `.gitignore` up to the repository
  root, `$GIT_DIR/info/exclude`, and the user's global `core.excludesFile`. Same doctrine as
  `bash-format`'s `--apply-ignore` work
  (#1817): the consumer's existing declarative scope statement is honored on the hook's
  direct-file invocation rather than a plugin-specific ignore-glob key being invented. The
  mechanism differs because the tools do: `shfmt` needs a flag to apply `.editorconfig`
  `ignore = true` to a named file, whereas `markdownlint-cli2` needs no flag and instead has no
  ignore vocabulary at all in six of its ten discoverable config names (the rule-only
  `.markdownlint.*` family), which is exactly the case that stayed broken.

  A **tracked** file is never treated as ignored, even when a pattern matches it: `git
  check-ignore` consults the index, and a file under version control is part of the reviewable
  artifact whatever the patterns say. The question is asked from the file's **own directory**
  with a bare `./name`. On Windows Git Bash an absolute path can arrive in POSIX-mount form that
  `git.exe` rejects with exit 128, and reading that as "not ignored" would have left the reported
  platform broken while Linux CI passed; a relative name has no drive letter to translate.
  Resolving it that way also costs no path normalization, so the check adds one process to a
  Markdown edit rather than the three a `cygpath`-normalized repo-root prefix strip would have
  (the existing telemetry spawn-budget tests hold that line). Git's repository-selection and
  discovery environment is cleared for the check, as `in_git_working_tree` already does: an
  inherited `GIT_DIR` from a session wrapper would let the PARENT repository answer, and a
  session inside a linked worktree under an ignored path (`.claude/worktrees/**`) would then read
  every file it edits as ignored.

  The check **fails toward linting**: git absent, the path outside the working tree, or
  `check-ignore` erroring leaves the run alone rather than skipping it. A scope check that fails
  closed disables the hook invisibly and repo-wide, with no output to notice it by.

- **`markdown_format_lint_gitignored` (boolean, default `false`)**: set `true` to lint
  gitignored files anyway. Read from the `CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_LINT_GITIGNORED`
  hook-process mirror, since shell-form hook commands reject `${user_config.*}` substitution
  (Plugins reference, "User configuration", https://code.claude.com/docs/en/plugins-reference,
  fetched 2026-08-08); a value that is not `true`/`false` falls back to the default and is never
  interpolated.

### Changed

- README documents the path-scope rule, its opt-out, and `markdownlint-cli2`'s own
  `ignores`/`gitignore` keys as the finer-grained lever for tracked files;
  `/markdown-format:setup check` gained a path-scope step that reports the repository's ignored
  Markdown as out of scope and the effective opt-out value.

## [0.9.1]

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

## [0.9.0]

### Changed

- **The hook now runs only in repositories that carry a discoverable markdownlint config
  (#1809).** `markdownlint-cli2` ships a built-in default rule set, so an ungated run imposed a
  style the repository never chose: both `--fix` rewrites (observed falsifying a quoted changelog
  line via MD004 and destroying a line-leading issue reference via MD018) and default-rule findings
  (~115 unactionable MD013 findings per audit session on repos with no chosen line length). The run
  is now gated on one of the ten config file names markdownlint-cli2 documents as automatically
  discovered, anywhere between the edited file's directory and the repository root, the same
  opt-in doctrine as `bash-format`'s shfmt gate. No config → no run, no notice, no
  install-markdownlint nag. A `package.json` `markdownlint-cli2` property does not open the gate
  (markdownlint-cli2 reads it only under an explicit `--config` flag; its README "Configuration"
  section, fetched 2026-07-31). Part of #1809's single-writer decision: by default at most one
  in-place rewriter matches any file class, which dissolves the undefined-precedence race with
  `spelling` this marketplace shipped for every Markdown edit.

## [0.8.6]

### Fixed

- **Shared `hook-utils.sh`: the OS temp tree is no longer treated as project content (#1769).**
  `hook::read_file_path` scoped a file to the project by prefix-matching `CLAUDE_PROJECT_DIR`, so a
  session whose project directory is the user's home admitted everything under the OS temp root,
  including Claude Code's own per-session scratchpad, which lives there. Hooks that lint, rewrite, or
  autocorrect then ran on throwaway files that are not project content and carry no project config to
  opt out with; the reported case was `spelling` autocorrecting a shell variable in a scratch
  script and silently breaking it. The guard now rejects a file inside the OS temp tree when the
  project root is outside it. The exemption is deliberate and required: when the project root
  itself lives under temp, its files are still accepted. That is how this repository's own hook
  suites run, from a `mktemp -d` fixture checkout. Temp roots come from `TMPDIR` / `TMP` / `TEMP`
  plus the POSIX defaults, canonicalized through the same pipeline the membership comparison
  already uses.
  Synced from `lib/hook-utils.sh`.

## [0.8.5]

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

## [0.8.4]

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
  and invisible to contributors whose checkouts sit on one that does not. This plugin's own
  `hook::physical_path` call sites, the unset-`CLAUDE_PROJECT_DIR` membership scoping and
  custom-rule path pinning, see the same expansion, and their fail-closed check for a
  canonicalization that returned its input unchanged is unaffected: the expansion runs only on
  the resolver's success path. Synced from `lib/hook-utils.sh`.

## [0.8.3]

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

## [0.8.2]

### Fixed

- **Carriage returns are normalized once at the source instead of twice at the
  end.** `0.8.1` stripped `CTX` and `SYSMSG` after they were composed, leaving
  `findings_raw`, which becomes `data.findings`, reading the raw linter output.
  A review called that a live leak on the telemetry channel; on Windows it is
  not, and the behavior turns out to be platform-specific. That array is built by
  piping into `jq -R`, and against a Windows jq build the carriage returns are
  already gone by the time jq emits. That is not established for the Linux jq
  this repository's CI runs, which has no text/binary mode distinction. There
  the normalization may be exactly what keeps the array clean. Which is the
  argument for normalizing at the source rather than downstream: a payload should
  not depend on which platform's stdio implementation is reading it, and one
  strip replaces four that would each have to be remembered when a fifth consumer
  appears. One consequence worth naming: the delta digest is hashed over
  `findings_raw`, so every digest recorded before this version invalidates once
  and produces one extra full-detail report per file. Self-correcting, and not a
  regression.
- **The carriage-return test could not fail. Twice, for two different reasons.**
  It grepped the report for `\r` while the stub that produced that report emitted
  plain LF, so it passed identically whether the stripping code existed or was
  reverted. A test that asserts a behavior and cannot fail is worse than no test:
  it reads as coverage. The stub now emits real CRLF under `STUB_CRLF`. The
  first rewrite of the assertion was **still** vacuous on three of its four
  channels: on Git Bash, reading a value back through `printf | jq -r | $(…)`
  normalizes CRLF pairs away, and every CR here sits at end of line, so a
  decoded-value check structurally cannot see them. Only the fix-count line,
  whose CR is mid-string, was visible. The assertion now inspects the
  two-character `\r` escape in the raw emitted document instead, which is the
  bytes the hook actually produces. Both rewrites were confirmed by
  revert-probe rather than by reasoning.
- **The `+N more rule(s)` suffix had no positive test.** Only the negative case
  existed, and the stub could emit at most two distinct rule codes, so the
  overflow path this feature was named for was structurally unreachable from the
  suite. The stub now spreads findings across a configurable number of rule
  codes, and the suffix is asserted with its count alongside the unchanged
  top-five histogram.

## [0.8.1]

### Fixed

- **The telemetry payload could be falsified rather than merely lost.**
  `build_data_json` handed the findings array to `jq -n` as an `--argjson`
  value. Windows caps a process command line at 32767 characters, and
  `data.findings` is deliberately uncapped, so the array blew past that
  somewhere between 300 and 600 entries (reproduced with the hooks' own jq:
  300 pass, 600 fail with `rc=126`, "argument list too long"). `jq` never ran
  and the fallback emitted an envelope claiming **zero** findings, with `tool`
  and `file` blanked, for the noisiest files in the repository, which are the
  ones a sink is most likely wired for. Telemetry is documented best-effort and
  lossy, so a *dropped* envelope is inside contract; one that *arrives*
  reporting a 600-finding file as clean is not. The array now reaches `jq` on
  stdin; `tool` and `file` stay as arguments, both bounded by a path length.
  The shared `hook::emit_telemetry` hands the finished payload over the same
  way (#1595), so an oversized envelope is currently dropped rather than
  delivered, the correct failure direction, and the one this change
  establishes. The 600-finding case asserts the invariant that holds either way
  and keeps holding once #1595 lands: lost, never falsified.
- **Carriage returns leaked into the report.** `markdownlint-cli2` is a Node
  process whose stdout is CRLF-terminated on Windows, and command substitution
  strips only the trailing newline, so every retained violation line carried a
  CR that survived JSON-escaping into `additionalContext` as a literal `\r`.
- **The digest-store prune ran on every Markdown edit and was unbounded in
  depth.** It now runs only when a *new* digest file is created, and carries
  `-maxdepth 1`. The steady state for a repeatedly-edited file already has one,
  so the common path no longer walks the directory at all.
  `CLAUDE_PLUGIN_DATA` is shared with the `trust-approvals` tree and with
  whatever a future version of this plugin puts there; a recursive age-based
  `-delete` has no business reaching into a sibling's state.
- **The rule histogram truncated silently.** It named the top five rules and
  stopped, so `MD013 x48` read as the whole story on a file where twelve more
  rules were firing. It now carries `+N more rule(s)`, the same way the finding
  list already reported its own remainder. A test asserts the suffix is absent
  when every rule fits, so it cannot become permanent decoration.

## [0.8.0]

### Fixed

- **Lint reporting is bounded instead of unbounded.** The hook appended every
  line of markdownlint's whole-file output to `additionalContext` on every
  touch, with no cap, no baseline, and no dedup, so a file edited repeatedly
  produced a full re-dump each time. Measured in one consuming session: 21 dumps,
  ~378 KB (~95K tokens), one file dumped eight times with byte-identical
  content, and 97% of one real file's 324 findings from a single rule that
  repository intentionally violates. Now every run reports the finding count
  and a rule histogram (which rules dominate, highest first), lists at most 20
  individual violations, and reports the omitted remainder as a count.
  markdownlint's own banner lines (its version, the resolved `Finding:` glob
  list, `Linting:`, `Summary:`) no longer enter the report at all. They say
  nothing about the edited file and cost context on every edit.
- **An unchanged finding set no longer repeats its detail.** The finding set is
  content-hashed per file per session under `CLAUDE_PLUGIN_DATA`; a repeat with
  the same set reports its summary and omits the per-finding lines. The
  **summary always goes out**. Suppressing the message entirely would
  reproduce, on this plugin, exactly the invisible-hook defect the disclosure
  below fixes.
- **A run that rewrote the file is no longer silent about it.** On the
  clean-after-fix path the hook emitted nothing at all, so `--fix` rewriting the
  user's file was indistinguishable from the hook not running. The count
  markdownlint-cli2 reports (`Attempted: N fixes in 1 file`) is now surfaced on
  both channels. It is only a count: `markdownlint-cli2` offers no per-fix
  detail, so neither can this hook.

### Added

- **`markdown_format_max_findings` userConfig (default `20`, `0` = unlimited).**
  Bounds the per-run violation listing only; the count and rule histogram are
  always reported. Read from the
  `CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_MAX_FINDINGS` environment mirror, because
  shell-form hook commands reject `${user_config.*}` substitution outright. A
  value that is not a non-negative integer falls back to the default and is
  never interpolated anywhere.
- Contract tests for the cap, the configurable cap (including a garbage value),
  the rule histogram, banner exclusion, the delta gate in both directions,
  uncapped telemetry, and the applied-fix disclosure.

### Changed

- The telemetry payload is deliberately **not** capped: a sink is a machine,
  and the cap exists to protect the model's context, not a log file.
  `data.findings` keeps its shape and its full contents.

## [0.7.1]

### Changed

- **Test scaffolding: migrated `mktemp -p` temp file/dir creation to the portable `mktemp "$DIR/template"` form.** BSD/macOS `mktemp` has no `-p` flag; the directory now rides in the positional TEMPLATE argument instead, which both GNU and BSD `mktemp` accept identically. Test-only: no hook behavior change. Part of #1527 (`markdown-format.test.sh`).

## [0.7.0]

### Security

- **Code-loading markdownlint configuration is now gated on explicit approval.**
  When the discovered configuration can execute repository-supplied code
  (`.cjs`/`.mjs` config files, or `customRules`/`markdownItPlugins`/
  `outputFormatters` module identifiers), the hook no longer runs
  `markdownlint-cli2` after a one-time non-blocking advisory. It skips the
  lint run, with a visible once-per-session notice on both channels, until the
  user approves that exact configuration-content state by creating the marker
  directory named in the notice (under `${CLAUDE_PLUGIN_DATA}/trust-approvals`).
  The approval signature is content-addressed over the configuration AND every
  repository file its string literals resolve to, through Node's CommonJS
  resolution candidates (`.cjs`/`.mjs`/`.js`/`.json`/`.node` extensions and
  directory `package.json`/`index.*` entry points), transitively, bounded.
  Since a YAML plain scalar carries no quotes, its path-shaped bare tokens are
  covered the same way. A change to the configuration or to a referenced
  repository module therefore revokes the approval, for example a branch switch
  swapping rule-module bytes under an unchanged config. The gate fails closed
  when `CLAUDE_PLUGIN_DATA` is unavailable or the module scan overflows its
  bound. A reference that RESOLVES outside the
  repository, such as a symlink aimed out of the tree or a `../` escape, refuses
  approval rather than being skipped: no signature over repository content can
  cover it, so re-aiming the symlink at a different existing external target
  would otherwise leave the approval valid while Node follows the new one. On a
  host with no canonicalizer the resolution degrades to the lexical path, which
  would read an escaping symlink as in-repository; a symlink whose physical path
  came back unchanged is the signature of that degradation and refuses approval
  too, the same fail-closed answer the membership scope already gives. Module-key detection in declarative
  configs is a fail-closed textual over-approximation rather than a second
  parser (which would only open a differential-parsing gap against
  markdownlint-cli2's own parser): the literal key words anywhere in the file
  gate as code-loading, and constructs able to synthesize a hidden spelling
  (JSONC `\uXXXX` escapes; YAML `\x`/`\u`/`\U` escapes, escaped line joins,
  `!!` tags) mark the configuration unverifiable: gated with no approval
  route, since text whose meaning cannot be read cannot be reviewed. Those two
  tiers are independent tests rather than a chain, so a config carrying a literal
  key AND an escaped module value still reaches the escape verdict instead of
  having it suppressed by the key match.

  **An executable (`.cjs`/`.mjs`) config that declares one of the module-loading
  keys now gets no approval route at all**, a deliberate narrowing.
  markdownlint-cli2 resolves those entries itself, so an entry may be any
  expression producing a string (`path.join(...)`,
  `["./rules","x.cjs"].join("/")`, a concatenation, a helper call, a value
  imported from elsewhere), and no text scan can enumerate that space. A repo
  that names custom rules from a JS config must move those entries to a
  declarative config, where they are data this scan reads exactly rather than an
  expression it would have to predict; an executable config that declares none of
  those keys stays approvable as before. A module specifier the scan cannot pin to
  a file likewise refuses approval, because a
  signature that omits the module would keep honoring an approval across
  arbitrary edits to it: any path-building machinery in a JS source
  (an import of the `path` module, refused at the import, because a call site
  can be spelled through any alias while the import cannot; `require.resolve`,
  `import.meta`, `__dirname`/`__filename`, `process.*`, template
  interpolation, string concatenation), a
  loader whose argument is not a plain quoted specifier, and a string literal
  carrying a letter-capable escape sequence (which Node decodes to a different
  path than the raw text). Detection is file-wide rather than anchored on a
  loader call: markdownlint-cli2 resolves `customRules` entries itself, so
  `customRules: [path.join(__dirname, "rules", "x.cjs")]`, or
  `[process.env.RULE]`, carries no loader token at all, and JavaScript permits
  a comment or newline at any token boundary, so `require/*c*/(…)` sits outside
  any fixed window. The loader test deletes every plainly-written call first and
  then looks for a loader token in the residue, which needs no window. Every
  pattern is POSIX ERE, with no `\b`, whose GNU-only meaning would turn the whole
  predicate into a silent pass under the macOS system grep this hook supports.
  Previously the hook warned once and executed anyway, so a malicious
  repository's checked-in config could run arbitrary code on a routine
  markdown edit. Declarative rule-only configuration is unaffected. The edit
  itself is still never blocked: the hook always exits 0.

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

## [0.6.5]

### Fixed

- C1 fd1-leak detector in the hook contract test: the differential threshold
  introduced in `0.6.2` (ported from `desktop-notification` `#751`) carried the same
  latent defect: `THRESHOLD_MS` was derived as `SINK_SLEEP * 1000 / 2`, so widening
  `SINK_SLEEP` widened the threshold proportionally and left the margin unchanged by
  construction (`#448`, reopened after reproducing on clean `main`: delta=3697ms
  false-fail with no leak present, in the `desktop-notification` copy this test was
  ported from). `THRESHOLD_MS` now asserts the real invariant directly,
  sink-sleep-minus-a-safety-margin rather than half the sleep, and `SINK_SLEEP` widens from
  6s to 8s (still under the 10s ceiling documented against EXIT-cleanup file-locking
  on Windows) for more absolute separation between ambient noise and the leak signal.
  The safety margin is sized so BOTH sides of the threshold clear the 2150ms of worst
  observed no-leak noise, not just the noise side: a threshold too close to the leak
  signal lets a load shift that inflates every baseline sample and then subsides
  before the slow run subtract real leak signal out of the delta, and the detector
  reports no leak. At `SINK_SLEEP`=8s and a 3000ms margin the threshold sits at
  5000ms: 2850ms of noise-side margin, 3000ms of leak-side margin.
  No behavior change for this plugin: the hook is untouched; test-only.

## [0.6.4]

### Fixed

- **Headless reconfigure recipe now preserves install scope (#1406).** The `claude plugin
  uninstall` → `claude plugin install ... --config` recipe in `skills/setup/SKILL.md` defaulted
  both halves to `-s user`. When this plugin is installed at `project` or `local` scope, that
  silently uninstalled a separate user-scope record while the effective project/local install kept
  loading, and the reinstall landed at a scope that does not load. Both commands now carry
  `-s <scope>`, sourced from what `claude plugin list` reports for this plugin, the same fix
  already applied to `session-flow` and `rate-limits` in #1393.

## [0.6.3]

### Fixed

- **Out-of-tree Markdown is no longer linted when `CLAUDE_PROJECT_DIR` is
  unset.** In an autonomous session whose working directory is not a repository,
  `CLAUDE_PROJECT_DIR` is unset and the hook previously linted the `.md`
  wherever it lived, including a lane's temporary comment-body composed outside
  any repository (e.g. for `gh issue comment --body-file`), firing repo-doc rules
  (MD041, MD013) that do not apply to it. The hook now falls back to
  git-working-tree membership when `CLAUDE_PROJECT_DIR` is unset: a file under no
  git working tree is skipped, while a repository file edited in such a session
  is still linted. Membership is decided on the physical path (symlinks
  resolved), matching the set-`CLAUDE_PROJECT_DIR` guard, so an in-repository
  symlink to an out-of-tree file cannot pull the external target into `--fix`.
  Where no canonicalizer is available the membership test fails closed: a
  symlink whose physical path could not be resolved is skipped rather than
  admitted on its lexical parent. The membership probe also clears Git's
  repository-selection and discovery environment variables, so an inherited
  `GIT_DIR`/`GIT_WORK_TREE` cannot answer for a directory that is not in a
  working tree. Behavior when `CLAUDE_PROJECT_DIR` is set is unchanged.

## [0.6.2]

### Changed

- Test-only: the C1 fd1-inheritance-leak detector in the hook contract test now measures the
  slow-sink cost *differentially*, as a baseline (fast sink, min of several runs) subtracted from
  the slow-sink run, instead of asserting a fixed 2000ms wall-clock bound. The fixed bound sat
  inside the machine- and load-dependent spawn-overhead band (already ~1.5s per hook on Windows
  Git Bash, higher under parallel suites) and would false-fail with no leak present. No behavior
  change for this plugin: the hook is untouched; shipped so the test stays reliable under load.

## [0.6.1]

### Changed

- Sync of the shared `hook-utils.sh`: the git-option parser distinguishes `--config-env`
  (an env-var name) from `-c`/`--config` (an inline value), and a `--config-env` alias for
  a guarded subcommand is refused by shape rather than by resolving the environment
  variable's value (`#740`). No behavior change for this plugin: it does not inspect git
  config values; shipped so consumers receive the shared library update.

## [0.6.0]

### Added

- **`statusMessage` declared on the hook's `hooks.json` handler** (hook-observability
  convention, `docs/conventions/hook-observability/`): a spinner label ("Formatting
  Markdown...") now shows while the hook runs. Config-only: no runtime behavior
  change.

## [0.5.4]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.5.3]

### Changed

- Documentation-only prose hygiene: reworded changelog entries and hook comments
  to describe past changes in consumer-meaningful terms, dropping
  maintainer-internal vocabulary and a cross-plugin reference. No behavior
  change to the hook or its output.

## [0.5.2]

### Changed

- Hook stdin is read via the shared `hook::buffer_stdin` helper (bounded `read -t`,
  default 2s) instead of a bare `cat`, so a Windows Win32-pipe late-EOF stall can no
  longer hang the hook indefinitely. Empty or timed-out stdin exits as a skip, matching
  the existing empty-payload behavior.

## [0.5.1]

### Changed

- Setup `check` downgrades every prerequisite absence from FAIL to INFO while
  the plugin's toggle is disabled (the hook exits through its enabled-gate
  before probing, so a deliberately disabled plugin is not broken).

## [0.5.0]

### Added

- **`setup` skill on the uniform contract.** `check` verifies the hook's runtime
  prerequisites read-only (Bash, `jq`, `markdownlint-cli2` resolution,
  discovered markdownlint config + trust boundary, effective toggle);
  `apply` re-checks and resolves, with guidance for system tools and the native
  toggle, and an explicitly requested `apply install-lint` as its only write
  path: `markdownlint-cli2` added as a dev dependency via the repository's own
  package manager (npm, pnpm, Yarn, or Bun, resolved from the repo's lockfile
  and `packageManager` field).
  Non-interactive when the action argument is supplied.

## [0.4.1]

### Changed

- Refresh of the bundled shared hook-utils library, which gains a git argv-grammar parser used by
  git-guard hooks. No behavioral change to this plugin's hooks.

## [0.4.0]

### Changed

- **Missing-prerequisite notices now reach the user too, once per session.**
  The jq and markdownlint-cli2 absence
  warnings now use the shared visible-skip mechanism: one notice per session on
  both channels (`additionalContext` for Claude, `systemMessage` for the
  user). Previously they were an `additionalContext`-only message repeated on
  every edit. Notice dedup state lives under `${CLAUDE_PLUGIN_DATA}/skip-notices`.
- Shared `hook-utils.sh` resynced with the new prerequisite-visibility helpers
  (jq-free notice emitters, once-per-session gate, jq gate).

## [0.3.0]

### Changed

- **Kill switch migrated to native `userConfig`.** The toggle is now the
  `markdown_format_enabled` boolean (default `true`), read by the hook through the
  native `CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_ENABLED` hook-process mirror. Configure
  interactively with `/plugin configure markdown-format` or headless via
  `claude plugin install --config KEY=VALUE`.

### Breaking

- The `HOOK_MARKDOWN_FORMAT_ENABLED` environment variable is retired and no longer
  read. A consumer that set it in a settings `env` block must
  re-express the value as the matching `userConfig` option. Zero-config behavior is
  unchanged (hook on, same defaults). The `HOOK_TELEMETRY_SINK` telemetry variable is unaffected.

## [0.2.0]

### Changed

- **Breaking:** renamed the plugin `markdown-formatter` → `markdown-format`, aligning with the
  hook-plugin `<tool>-format` verb family (`javascript-format`, `python-format`, `powershell-format`).
  This is a hard break with no marketplace `renames` entry: uninstall `markdown-formatter` and
  run `/plugin install markdown-format@<marketplace>`. Skills, hook behavior, telemetry `hook`
  value (`markdown-format`), and the `HOOK_MARKDOWN_FORMAT_ENABLED` kill switch are unchanged.
