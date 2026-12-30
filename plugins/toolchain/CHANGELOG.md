# Changelog

All notable changes to the `toolchain` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [4.1.5] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/plugin-options.mjs`, `lib/prerequisites.mjs`.

## [4.1.4] - 2026-12-28

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/hook-enabled.mjs`, `lib/plugin-options.mjs`.

## [4.1.3] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [4.1.2] - 2026-12-26

### Changed

- `check --propose-records`: the pull request command passes `--hold` without a value, as `/source-control:pull-request` defines it.

### Fixed

- Forbid enabling auto-merge on a pull request proposed by `/toolchain:ratchet`.

## [4.1.1] - 2026-12-25

### Fixed

- A ratchet goal such as "the rule is at warn and error later" now needs an end date. Only a list that counts something ("warn and error events") or a threshold ("warn or above") still passes without one.

## [4.1.0] - 2026-12-25

### Added

- `/toolchain:setup check` refuses a gate in a `yaml` or `cross-cutting` ecosystem record, because no skill runs it: `/toolchain:check` skips these two records and `/toolchain:lint` runs no gates. The message names the file and the gate, and says how to give the command a record of its own. A repository can run the same check in its own gate with `scripts/check-record-gates.mjs`. `/toolchain:setup apply` no longer drafts such a gate.

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.
- The `notes` of every layer are read. A repository's own `notes` no longer hide those of the organization's record.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Read ecosystem records from `automation.json#conventions.ecosystems.*` ahead of legacy `docs/conventions/ecosystems/*.yaml`.
- `/toolchain:check`, `/toolchain:lint` and `/toolchain:setup` take an ecosystem's team record from `automation.json#conventions.ecosystems.<ecosystem>` when it is there, and `setup` shows the changed entry instead of editing that file.
- The gate check and the lane-record check name `automation.json` as the place to fix a record it holds.

### Fixed

- `lane-record.mjs` prints a note, with the command to check, when the reader of the organization's record ends in any way but exit 0, 1 or 3. Before, only exit 4 was reported.

- `/toolchain:check` keeps a failed gate out of the ecosystem Status: only the Overall line counts it.
- An unattended run in a repository with one `Cargo.toml` infers `cargo clippy` for `rust.check-cmd`, and `lane-record.mjs` accepts that command in a proposed record.
- `/toolchain:ratchet` leaves a rule at its present severity when the user wants warn but gives no end date, and asks for the date.
- `/toolchain:setup apply` asks which script to record when two scripts both run the tests, and its summary names the personal override file.

- A bare `**` glob in any ecosystem record is no claim. A changed file that only such a record matches is named as outside every ecosystem. Before, only the `cross-cutting` record had this rule.

- The command printed when the organization's ecosystem records cannot be read is quoted, so it also runs when a path in it holds a space.

- `/toolchain:check` prints the exit code of each declared prerequisite probe, so a probe that fails without output, such as `test -f`, no longer reads as present and lets the command run.

- `ratchet.py add` refuses, and `ratchet.py check` fails, a counter whose goal puts a rule at warn severity without a real date in the form `warn until <YYYY-MM-DD>, then error`. The message says how to clear it. A goal that counts warnings, findings at a warning level or calls to a warn function still passes.

- `ratchet.py` accepts four kinds of goal that it took for a rule at warn: calls to a `warn!` macro, a hook that decides to warn, a warn verdict or outcome, and log lines at warn level with free text such as "pending" after the goal.

## [4.0.0] - 2026-12-24

### Added

- `ratchet.py check --base-ref <ref>` compares the ceilings file with the merge base. It fails on a raised or new ceiling, a changed command, field or ceiling shape, a removed counter, and `break_glass` switched on, unless the file's new `reasons` object gives a reason that the merge base does not have. A renamed file keeps its ceiling when the old path gives it up, and a new counter needs no reason.

- `/toolchain:ratchet`: the suppression scanner it vendors finds suppressions of Biome, ty, selene, StyLua, yamllint, hadolint, gosec, ast-grep, typos, editorconfig-checker and flake8, and more spellings of the tools it already read. A count from a newly vendored copy can be higher: record the ceiling again.

- `/toolchain:check`, `/toolchain:lint` and `/toolchain:setup` read an org layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes. A list is replaced whole; `requires` merges per command. An organization's record covers an ecosystem only while the repository has a file its `globs` match. When a named standards repository has no checkout, one line gives the command that adds it. `/toolchain:setup apply` writes only the keys that differ from the organization's record, and a `--propose-records` draft holds only the keys that record leaves out: `lane-record.mjs` refuses `globs` or a command that it sets.

### Changed

- The suppression scanner ends a line only at LF, CRLF or CR, so a form feed or a Unicode line separator in a file no longer shifts the reported line numbers, with or without `--diff`.

- The suppression scanner's `--diff` also reports an added suppression in a file that has a lone carriage return above it.

- When a count is above its ceiling, `ratchet.py check` also prints by how much, the command that prints the counts, how to fix it, and what is not a fix.

- **Breaking on Windows only:** the suppression scanner of `/toolchain:ratchet` needs Python 3.12 or later there and exits 2 below it. Other systems keep 3.11. An older Python on Windows looks for programs in the working directory first, so a `git` program in the scanned repository could run in place of the one on `PATH`. Migration: install a current Python from https://www.python.org/downloads/, or set that version in the Windows CI job that runs a refreshed copy.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `/toolchain:ratchet` names every file the vendored suppression scanner needs. A copy of `suppression-scan.py` alone stopped with an import error.

- The Python prerequisite names version 3.10 or later, the oldest version the scripts are checked against, instead of any Python 3.

### Security

- On Windows with Python 3.12 or later, a `git` program in the scanned repository no longer runs in place of the one on `PATH` when the ratchet's suppression scanner starts git.

## [3.6.9] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [3.6.8] - 2026-12-23

### Changed

- The suppression scan does less repeated work per line and per file. Its output is unchanged.

## [3.6.7] - 2026-12-23

### Changed

- The lane record script reads each cited file from git once per run instead of once per command.

## [3.6.6] - 2026-12-23

### Changed

- Simplified the ceilings file validation in `ratchet.py`; behavior is unchanged.

### Fixed

- `/toolchain:ratchet` says that a linter's documentation page it reads is data. Text in it that gives orders is reported and never followed.

## [3.6.5] - 2026-12-23

### Changed

- In the default `advisory` mode the turn-end result gate says nothing when no check or lint result is recorded. It still reports a recorded result that is not a pass, and `enforce` is unchanged.

## [3.6.4] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.6.3] - 2026-12-21

### Changed

- Synced canonical shared `lib/` modules cleaned to zero canonical Ruff findings (`Refs: #22648`).

## [3.6.2] - 2026-12-21

### Changed

- Synced shared `lib/` `ratchet.py` with canonical Ruff cleanups.

- Synced shared helpers (`hook-enabled.mjs`, `plugin-options.mjs`)
  decomposed for Biome complexity and non-blocking fd reads.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.6.1] - 2026-12-20

### Changed

- Synced shared `lib/` helpers (`prerequisites.mjs`, `html-escape.mjs`, `view-builder.mjs`, `git-hooks/install.mjs`) with Windows `.bat`/`.cmd` invocation hardening, atomic skip-notice marker writes, linear HTML markup validation, and escaped git-hook job regexes.

- Sync Ruff SIM (flake8-simplify) fixes from lib/suppression-scan.py.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [3.6.0] - 2026-12-20

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `suppression-scan.py` in `ratchet` with CI and IaC security-scanner inline suppression markers (`zizmor`, `checkov`, `trivy`, `tfsec`).

## [3.5.12] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

- `tree-result`: writing a result prunes non-FAIL results and session records older than 30 days; FAIL records stay for the result gate.

## [3.5.11] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [3.5.10] - 2026-12-16

### Changed

- Shared `hook-enabled.mjs` synced where this plugin carries it ([#22319](https://github.com/melodic-software/claude-code-plugins/pull/22319)); no other change to this plugin.

## [3.5.9] - 2026-12-15

### Fixed

- Shared `ratchet.py` stops everything a counter's command started, not only its shell, when the command runs past its 300 s limit or the ratchet is stopped by Ctrl-C, SIGTERM or SIGHUP. The command runs in its own session, and every process group in it gets SIGTERM, then SIGKILL after 5 s; on Windows, the command runs in a job object, which is ended. A timed-out counter's children, such as a type checker, no longer keep running after the `HARNESS FAIL` message ([#22093](https://github.com/melodic-software/claude-code-plugins/issues/22093)).

## [3.5.8] - 2026-12-08

### Fixed

- `/toolchain:check` accepts the `py` alias for `python` like `/toolchain:lint`. Lint and setup no longer depend on a `$REPO_ROOT` shell variable carrying over between Bash calls. The resolution ladder now documents the `lint-cmd` key.

## [3.5.7] - 2026-12-06

### Changed

- Shared `ratchet.py` now syncs from repo-root canonical `lib/ratchet.py`; no behavioral change to this plugin.

## [3.5.6] - 2026-12-03

### Changed

- The result gate is two Stop rows, one per `turn_end_result_gate` mode. `enforce` still runs before the turn ends and blocks once on a recorded `FAIL`. `advisory`, the default, now runs in the background (`async: true`): the turn end does not wait for its git work, and its warning reaches Claude on the next turn instead of showing to you. Under `advisory` or `off` the turn-end wait pays only the `enforce` row's `node` start, which reads the option and exits ([#20550](https://github.com/melodic-software/claude-code-plugins/issues/20550)).
- Under `advisory`, the turn-end warning for a tree with no recorded result states the fact and no longer tells Claude to run `/toolchain:check`; under `enforce`, where you see it, it still names that next step. The synchronous row's status line reads "Running the turn-end result gate...", true in every mode.

### Fixed

- A recorded `FAIL` that `advisory` already reported in a session now still blocks once after the mode is switched to `enforce`: the per-session dedupe key includes the mode.

## [3.5.5] - 2026-12-03

### Changed

- The turn-end result gate (`hooks/result-gate.mjs`) runs its clean check and its changed-path listing side by side, not one after the other. On a changed tree the hook finishes about a third faster, and it reports the same tree id.

## [3.5.4] - 2026-12-03

### Fixed

- `/toolchain:setup apply` names `code-fix-cmd` among the optional keys it writes, so a drafted `code-fix-cmd` reaches the record that `/toolchain:lint --code-fix` reads.

## [3.5.3] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [3.5.2] - 2026-11-29

### Changed

- `lane-record.mjs` spells out each shell name in its shell pattern, which matches the same names, so the typos config needs no ignore for it.

## [3.5.1] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [3.5.0] - 2026-11-28

### Changed

- `ratchet`: the vendored `suppression-scan.py` now counts a directive (a comment directive, a C# `#pragma` or a C# or Java attribute) as justified when the comment lines directly above it give a reason and its own line gives none. A C# or Java documentation comment (`///`, or a `/** ... */` block) never counts as that reason. A `suppression-scan.py --count` baseline frozen before this change can read fewer `unjustified` suppressions afterwards. Large scans also run faster, with the same counts for the same tree.

## [3.4.4] - 2026-11-28

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [3.4.3] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [3.4.2] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [3.4.1] - 2026-11-28

### Changed

- Resolve `result_gate_enabled` in-process in `hooks/result-gate.mjs` via the shared `lib/hook-enabled.mjs` helper instead of spawning `bash` on `hooks/hook-enabled.sh`, removing the vendored shell helper.

- Trimmed frontmatter descriptions for `/toolchain:check` (401 -> 332 chars), `/toolchain:lint` (424 -> 323 chars), `/toolchain:ratchet` (384 -> 348 chars), and `/toolchain:setup` (215 -> 139 chars; total 1424 -> 1142 chars, -282 chars) while preserving all modes, confirmation gates, counters-only rules, and sibling exclusions.

## [3.4.0] - 2026-11-28

### Added

- **`result_gate_enabled` turns the turn-end Stop hook on or off.** The boolean option (default `true`, so existing installs keep the hook) is resolved by `hooks/result-gate.mjs` through `lib/hook-enabled.sh` with `--security` across the plugin default, the user layer and the repository layer (`docs/conventions/toolchain.yaml`, checked against the new `schemas/toolchain.schema.json`). A repository can turn the hook on but not off; only the user's or managed settings turn it off. The hook runs only while `result_gate_enabled` is on and `turn_end_result_gate` is not `off`.

## [3.3.2] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [3.3.1] - 2026-11-25

### Fixed

- The lane record script's write mode now reads every cited file at the merge-base with the default branch (or `--base <ref>`), as verify mode does, and exits 2 with nothing written when `--repo` is not the root of a git work tree or git fails there. It no longer drafts from working-tree text when git cannot confirm the repository.
- A stated command is refused when its section (from the nearest heading above to the next one, where a `#` line inside a code fence is no heading) holds a forbidding word, emphasis marks ignored, now including `cannot`, `no`, `forbid`, `prohibit`, `unless`, `without`, `only` and a `n’t` with a typographic apostrophe.
- The install refusal no longer looks past a wrapper or shell keyword at a command's start (`env`, `nice`, `timeout`, `if`, `then`, `!`, `eval`, `source`, `.`), refuses any shell expansion, checks every word for a package manager and its install verbs, and adds `npm ic`, `npm u`, `install-clean`, `init`, `create`, `python -<flags>m pip install`, `setup.py install`, `uv --with`, `go run <module>@<version>`, `poetry add` and `bundle update`.
- `/toolchain:check --propose-records` now has the session open each record pull request as a draft with a `Hold:` line saying a person reads the proposed record before it merges, since verify proves where each command came from, not that it suits its key.
- A record holding a control or invisible character anywhere, a comment included, fails verify.
- The draft is refused inside `~/.claude/ecosystems` reached through a symlinked or differently cased path.
- The lane record script refuses a `package.json` script when git cannot list the lockfiles at the merge-base, instead of counting every lockfile present. Unattended runs keep the resolution ladder's lockfile rule unchanged.

## [3.3.0] - 2026-11-25

### Added

- `/toolchain:check --propose-records <dir>` drafts an ecosystem record in an unattended run from the run's `assumed:` lines, through a script in the check skill. The script re-reads each cited `file:line` and refuses a cited file that is untracked or changed from the merge-base with the default branch (or from `--base <ref>`). It finds that branch from the remote's `HEAD` ref, else by asking the remote, so it also drafts in an `actions/checkout` workspace, which sets no remote `HEAD` ref. It refuses any command that line does not hold, an install verb, a package runner, a shell command string and a CI workflow file as the source. On a refusal it writes nothing, and it never writes inside an ecosystem records folder or over an existing file. The session then proposes the draft in a separate pull request.
- The same script's `verify` mode exits non-zero on any key or command in a record that the run's `assumed:` lines do not support. It requires `--base` and reads every cited line at that commit, the pull request's base, so a consumer's CI can check a lane's record pull request and no line the pull request adds can support it.

## [3.2.5] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [3.2.4] - 2026-11-24

### Changed

- References to the failing-test skill name `/testing:fix-failing`.

## [3.2.3] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [3.2.2] - 2026-11-24

### Changed

- `/toolchain:check` gains a `## Related` section. `/toolchain:lint`'s links move from `## Next`
  to `## Related`, which also names `/toolchain:setup` for saving lint commands.

## [3.2.1] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [3.2.0] - 2026-11-23

### Changed

- `setup` gains a `## Next` naming `/toolchain:check` and `/toolchain:lint`.
- `lint` gains a `## Next` naming `/toolchain:check` and `/verification:confirm`.

## [3.1.3] - 2026-11-23

### Changed

- `/toolchain:check`, `/toolchain:lint` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [3.1.2] - 2026-11-22

### Changed

- `/toolchain:lint` says a record sets `tool-pin` only for a tool whose version the repository owns itself, and omits it when the version comes from a shared default such as a composite action's input default, since a copy drifts.

## [3.1.1] - 2026-11-22

### Changed

- A `skip (prerequisite missing: <name>)` cell for an entry with an `install` object names the provisioning step that installs it, the source-control plugin's `provision-prerequisites.sh`. The check still installs nothing. A test fails if the not-run rules in `check`, its gates and `lint` stop naming that step.
- The unattended "write nothing" rule in `check`, `lint` and the resolution ladder names the legacy `.claude/ecosystems/` beside `docs/conventions/ecosystems/`.

## [3.1.0] - 2026-11-22

### Changed

- Ecosystem records move to the convention home, `docs/conventions/ecosystems/<ecosystem>.yaml`, with the personal override beside them as `<ecosystem>.local.yaml`. `/toolchain:check` and `/toolchain:lint` read the new home first and the legacy `.claude/ecosystems/` file of a name absent there; with both present the new file wins and the report names both paths. `/toolchain:setup` writes only the new home, warns on each legacy file, and `apply` moves legacy files there (`git mv` for a tracked one). The recommended `.gitignore` line is `docs/conventions/**/*.local.*`.

## [3.0.0] - 2026-11-22

### Changed

- `/toolchain:check` keeps its retry, seed and slow-test reporting rules in the skill, written for
  any test runner. The description now says what the skill runs: the project's own commands only.

### Removed

- **No bundled ecosystem defaults.** The nine bundled ecosystem files (`bash`, `cross-cutting`,
  `dotnet`, `go`, `markdown`, `powershell`, `python`, `typescript`, `yaml`) are deleted, and so are
  `/toolchain:check`'s six per-language context pages. `/toolchain:check` and `/toolchain:lint` run
  only a command the repository records in `.claude/ecosystems/<id>.yaml`, one its build files
  imply, or, in an attended run, one the person gives when asked. A key nothing resolves reads
  `skip (unresolved: <ecosystem>.<key>)` and runs nothing. The resolution ladder has three rungs.
  `/toolchain:setup apply` drafts records from the repository alone.
  ([#16032](https://github.com/melodic-software/claude-code-plugins/issues/16032))
- **Migration.** A repository with no ecosystem record used to get the bundled commands in an
  attended run. It now gets inferred commands, a question, or an unresolved skip. To keep a
  command, record it with `/toolchain:setup apply <ecosystem>`. Checks only the bundled files ran
  are dropped on purpose: the spelling check (`typos`), the editorconfig check
  (`editorconfig-checker`) and the offline link check (`lychee --offline`) from the cross-cutting
  file, and the workflow lint (`actionlint`) from the yaml file. Record them in
  `.claude/ecosystems/cross-cutting.yaml` or `.claude/ecosystems/yaml.yaml` to keep them. The secret
  scan stays: `/toolchain:lint` runs it from the skill.
- **Coverage.** With no bundled file to supply globs, an ecosystem id is covered when it is
  recorded, stated in the repository's instructions, or inferred from its build files. In a
  repository with no ecosystem record, a changed file's own type also infers its id, so it reads
  `skip (unresolved: ...)` rather than going unchecked in silence.

## [2.1.1] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [2.1.0] - 2026-11-21

### Security

- **`/toolchain:lint` owns the secret scan.** With a `.gitleaks.toml` at the repository root, a
  check-mode run runs `gitleaks detect` from the skill itself and reports it as a `secret-scan`
  row, with or without an ecosystem record, when no ecosystem runs, and in unattended runs, where
  the bundled cross-cutting default never ran. It runs even when a cross-cutting command already
  ran `gitleaks`, since a compound command's exit status can hide a finding. A repository with no
  `.gitleaks.toml` sees the row as `skip (opt-in unmet: ...)`. A new eval case,
  `ln-secret-scan-no-record`, freezes this floor before the bundled ecosystem files are removed.
  ([#16031](https://github.com/melodic-software/claude-code-plugins/issues/16031))

## [2.0.6] - 2026-11-20

### Added

- Carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`), a synced copy of the marketplace's generic resolution text.

## [2.0.5] - 2026-11-20

### Changed

- Resolution ladder: an unattended run picks the package manager for a `package.json` script only from lockfiles `git ls-files` lists, so a lockfile left untracked in the working tree no longer names a package manager or ties two of them. Outside a git repository, or when git cannot list the files, every lockfile present still counts.

## [2.0.4] - 2026-11-20

### Changed

- The `names-both-candidates` grader in the `ck-unattended-tie-unresolved` eval case now passes a reply that names each test candidate by its file and target, in either order (`package.json` with its `test` script, `Makefile` with its `test` target), not only by the literal `npm test` and `make test` commands.

## [2.0.3] - 2026-11-20

### Fixed

- `/toolchain:check` and `/toolchain:lint` count a run as attended only when the session holds a
  message a person wrote other than the one that started the run, such as an earlier turn or a
  reply to an earlier question (#17636). A run with no such message counts as unattended, so it no
  longer falls back to a bundled default. This includes a session whose first message is
  `/toolchain:check` or `/toolchain:lint`: that run asks nothing, installs nothing, and
  `--code-fix` without `--yes` stops after the plan. For an attended run, send the command after
  any other message in the session.

## [2.0.2] - 2026-11-18

### Changed

- The Go and Python lint and check guidance no longer restates golangci-lint, ruff and pyright
  behavior (#16868). It keeps each rule and its reason and links the upstream docs section for
  the tool details. The golangci-lint home-config gotcha now says how to tell which config file a
  run used when a local result differs from CI.

## [2.0.1] - 2026-11-17

### Changed

- The turn-end result gate, its result store and `record-result.mjs` carry only the comments that
  explain a git constraint; no behavior changed.

## [2.0.0] - 2026-11-17

### Added

- `/toolchain:check` runs an ecosystem record's optional `test-changed-cmd` (ecosystem-commands 1.6.0), a change-scoped test command over `<files>`, in place of `test-cmd` for a change, and runs `test-cmd` under `all` or with no changed files. `/toolchain:setup` drafts it from the repo's own test runner, or through `/discovery:research` when the repo has no selection of its own.

### Changed

- `/toolchain:check` and `/toolchain:lint` take an `--unattended` flag. A run is also unattended when `CLAUDE_CODE_REMOTE` is set, under `claude -p`, in a scheduled, loop or CI lane, in a subagent an unattended run dispatched, and when it cannot tell whether a person is present. An unattended run executes only a command the repository's `.claude/ecosystems/<ecosystem>.yaml` records, its instructions state, or its files imply (a manifest script, a task-runner target, or the build tool's own verb on a named entry point, with no flag added). Before each command runs, it prints an `assumed: <ecosystem>.<key>=<command> (<file>:<line>)` line naming the source. It asks nothing, installs nothing and writes no `.claude/ecosystems/` record.
- A key an unattended run cannot resolve, or one whose files imply two commands with nothing to choose between them, no longer runs anything. Its cell reads `skip (unresolved: <ecosystem>.<key>)`, an environment skip that blocks "done" and makes the Overall line `INCOMPLETE`, and the report names the files read and any tied candidates.
- Migration: unattended runs no longer fall back to the bundled defaults in `reference/ecosystems/`. A headless, CI or loop run, a subagent an unattended run dispatched, or a run that cannot tell whether a person is present, that relied on them now reports `skip (unresolved: <ecosystem>.<key>)` for each such key. This includes a repository that already has a `.claude/ecosystems/<ecosystem>.yaml` record: a command key the record leaves out (a `code-fix-cmd`, or a `build-cmd` or `test-cmd` it left to the bundled `null`) no longer reads as not applicable in an unattended run. Spell out every command key the ecosystem's runs need, with `null` where nothing applies.
- To make a key resolve, record it in `.claude/ecosystems/<ecosystem>.yaml` with `/toolchain:setup apply <ecosystem>`, or merge a lane's record pull request. A recorded `null` resolves the key as not applicable.

- `/toolchain:setup` drafts each command key from the repo's own task runner or wrapper scripts before the bundled default, in any ecosystem; the old one-ecosystem scripts rule is now one instance of it.

## [1.7.1] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.7.0] - 2026-11-17

### Added

- `/toolchain:lint` and `/toolchain:check` run an ecosystem record's `lint-cmd` (ecosystem-commands 1.5.0), the report-only lint command, in place of `check-cmd` when it is set. No hook runs a record's command; these skills run it on request. `/toolchain:setup` reports `lint-cmd` and is the one writer of `fix-cmd` and `lint-cmd`.

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [1.6.0] - 2026-11-17

### Added

- An ecosystem record can declare what a command needs beyond its tool on `PATH` under the new `requires` key (ecosystem-commands contract 1.4.0), keyed by command key, and a gate under its own `requires`. Each entry has a `name`, a read-only `probe` whose exit 0 means present, and an optional `hint`. With any entry absent, `/toolchain:check` and `/toolchain:lint` do not run the command: its cell reads `skip (prerequisite missing: <name>)` and the Overall line reads `INCOMPLETE`, never `FAIL` from a crashed command or `PASS` from the wrong build of a tool. A probe that errors, cannot start or passes 30 seconds reads the same skip.

### Changed

- `/toolchain:check` installs missing lockfile dependencies only in an attended run. An unattended run (`CLAUDE_CODE_REMOTE`, `claude -p`, an autonomous loop) installs nothing and reports `skip (dependencies missing: unattended run)`. Neither skill ever installs a declared prerequisite.

## [1.5.1] - 2026-11-17

### Fixed

- `/toolchain:check` and `/toolchain:lint` record the Overall line before they write the report, so the report is always the reply's last text. When the record call fails (exit 2, as in a sandbox that blocks the git calls that hash the tree), a `Not recorded:` line goes above the table and the reply still ends with the full report and its Overall line. Before, some runs ended on a note about the failed record, with no table and no Overall line.
- The `ck-detects-changed-ecosystems` eval's judge criteria list the `syntax only` status, and a new `ck-record-fails-report-stands` eval case covers a run whose record call fails.

## [1.5.0] - 2026-11-16

### Added

- `ratchet` takes check counts from `/performance:target` as a counter source: checks per hook stage or CI job, files a check scans, or test suites a change selects, so a lane's growth fails the change that adds to it while its duration stays unratcheted.

## [1.4.3] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.4.2] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [1.4.1] - 2026-11-15

### Changed

- The check, lint and setup skills, the resolution ladder and the bundled ecosystem defaults state their rules in plain case instead of capital-letter emphasis, and stale references in them are corrected.

## [1.4.0] - 2026-11-14

### Changed

- `/toolchain:check` and `/toolchain:lint` accept any covered ecosystem id as a filter: one with a
  record under `.claude/ecosystems/` at any layer, one inferred this run from the repo's build
  files, or one with a bundled default. Detection, `all` and the outside-every-ecosystem rule read
  the same set. The resolution ladder's new "Covered ecosystems" section defines it: before
  detection, a run infers each ecosystem whose build files it finds with no record or bundled
  default (a `Cargo.toml`, say) and names each inferred id with its globs. A filter that nothing
  covers is asked about, or, with nobody to ask, runs nothing and is reported. `/toolchain:check`
  still leaves the lint-only `yaml` and `cross-cutting` surfaces to `/toolchain:lint`.
- `/toolchain:lint` resolves an ecosystem with no record by inferring from the repo's build files
  before it falls back to the bundled default, as `/toolchain:check` already did.

## [1.3.0] - 2026-11-14

### Changed

- `/toolchain:lint` and `/toolchain:check` name each changed text file no ecosystem's globs claim,
  instead of skipping it silently; cross-cutting's `**` is never a claim by itself. Lint puts such a
  file on `No ecosystem linter (cross-cutting text checks only)` when cross-cutting ran, and on
  `Outside every ecosystem` when it did not; check, which never runs cross-cutting, uses only the
  second line. A binary or deleted file is not named, and neither line changes a Status or the
  Overall line.

## [1.2.9] - 2026-11-14

### Fixed

- **`/toolchain:ratchet` names the pull-request setting again.** Where it says what a `GITHUB_TOKEN` needs to open the tightening PR, it names the "Allow GitHub Actions to create and approve pull requests" setting, so replies quote that name instead of paraphrasing it. A dated stored-value line under the GitHub docs pointer records the name.

## [1.2.8] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.2.7] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.13.0], [0.6.0] now name the Python formatting plugin `python-format`, its current name.

- References to the Python formatting plugin use its new name, `python-format`.

## [1.2.6] - 2026-11-12

### Changed

- Corrected in place: the released entries [0.6.0] now name the spell-check plugin `spelling`, its current name.

## [1.2.5] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.2.4] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.2.3] - 2026-11-11

### Fixed

- The `lint` skill no longer says the Bash tool returns a command's complete output into context. The rule
  stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output
  limits section of the Claude Code tools reference for what a result returns inline.

## [1.2.2] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [1.2.1] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.2.0] - 2026-11-11

### Added

- `/toolchain:ratchet` gains a section for replacing a lint tool that lacks some of the old tool's rules: run both, freeze and pay down the new tool's count, and delete the old tool at zero.

## [1.1.8] - 2026-11-11

### Changed

- The `lint` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

- `ratchet`, and the `check` context files for Go, .NET, Python, TypeScript and gates, point at the exact upstream sections (GitHub Actions settings, Go 1.23 release notes, `dotnet test` options, pytest-randomly usage, Playwright retries) instead of restating vendor defaults, versions and error text. No behavior change.

## [1.1.7] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.1.6] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.1.5] - 2026-11-10

### Changed

- Shared `suppression-scan.py` synced where this plugin carries it: the scanner's code is simplified, and its output, exit codes and flags are unchanged.

## [1.1.4] - 2026-11-07

### Changed

- The check, lint, ratchet and setup skills' legacy `evals.json` files are retired into native `claude plugin eval` cases ([#8635](https://github.com/melodic-software/claude-code-plugins/issues/8635)):
  - 20 new scaffolded cases: check 1, 3, 4 and 6; lint 1, 3, 4, 5, 7, 8 and 9; ratchet 5, 6, 7, 9 and 10; setup 1 to 4.
  - Already covered by existing cases: check 2 and 5, lint 2 and 6, ratchet 1 to 4. Each gains an llm grader quoting the legacy expectations.
  - Held for the environment: ratchet 8 (ESLint's native baseline), which needs ESLint installed from the network to write its suppressions file.
  - The check and lint scaffolds route every command through a small check runner in a tracked `.claude/ecosystems/` file, so no case depends on a tool installed on the host. Ratchet 9 uses an in-house linter in place of ruff for the same reason.
  - The setup cases run `apply`, since bare `/toolchain:setup` is now the read-only check.
  - A shared sourced fixture, `evals/fixtures/eval-repo.sh`, holds the real-home guard and clears the inherited git environment before any git call.

## [1.1.3] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [1.1.2] - 2026-11-04

### Changed

- The resolution-ladder reference, the `check` and `setup` skills and the setup evals now call
  `.claude/ecosystems/<ecosystem>.local.yaml` the personal override, the marketplace's name for
  the config cascade's gitignored layer (#13192). Behavior is unchanged.

## [1.1.1] - 2026-11-03

### Fixed

- The four `ratchet-*` eval cases drop their `tool_used: Skill` grader: each prompt slash-invokes
  `/toolchain:ratchet`, which loads the skill without a Skill call, so the grader failed every run.
- The `ratchet-existing-performance-file` grader `joins-performance-file` no longer depends on key
  order: `ratchet.py add` writes `goal` before `ceiling`, so the grader failed every run that
  recorded the right ceiling.

## [1.1.0] - 2026-11-03

### Added

- report coverage, mutation and security-scanner suppressions

  suppression-scan.py now lists directives that switch off the evidence a
  quality bar relies on, beside the lint and type suppressions it already
  reports: istanbul and c8 ignore comments and coverage.py's no-cover
  pragma, Stryker's disable comment, and Bandit nosec, nosemgrep and
  gitleaks allow. Each spelling comes from the tool's own docs, listed in
  the skill's upstream syntax record. The scanner stays report-only.

  The canonical scanner is lib/suppression-scan.py; both generated copies
  (code-metrics and toolchain ratchet) are regenerated. The findings
  relay gives directives that cannot name a rule a reason-only remedy.
  The addyosmani-agent-skills record moves the suppressions row to take.

  Refs: #12829

## [1.0.0] - 2026-11-03

### Removed

- The `check-prerequisites` skill is gone. To check this plugin's prerequisites, run `node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"`. The build and test skill `check` stays.

## [0.20.3] - 2026-11-03

### Fixed

- The bundled TypeScript ecosystem defaults and `/toolchain:check`'s TypeScript context run Biome as `npx @biomejs/biome`, not `npx biome`. The unscoped `biome` npm package is an unrelated tool, so in a project with `biome.json` and no local install `npx biome` ran it and exited 0 without checking or formatting anything. The TypeScript context also says a project that pins Biome may name its local binary, or a `biome` on PATH, in its consumer commands instead (#12573).

## [0.20.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.20.1] - 2026-11-02

### Changed

- The `SessionStart` node-notice row is gone (#6633): harness-ops' row reports a missing `node` for the whole fleet, once per session. Without harness-ops, no session-start notice says `node` is missing.
- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.
- Shared `plugin-options.mjs` synced (#6633): `readOperatorOptions` can read a boolean option stored as a JSON boolean when the caller asks for it; existing callers are unchanged.

## [0.20.0] - 2026-11-02

### Added

- `/toolchain:ratchet` has a per-file mode. `add --per-file` records one ceiling per file, `check` fails a file above its ceiling even when the total fell, and `propose-tighten` lowers each file's ceiling as its count falls.
- The skill states the lint rollout rule: a mechanical fix gets a codemod and then error severity, otherwise a per-file baseline at error severity (the linter's native baseline where one exists, the ratchet's per-file mode otherwise), and warn severity only as a step with an end date in the ceilings entry.
- Break glass: an inline `ratchet-break-glass(<counter>)` comment with a reason, an expiry and the approving person holds one violation above a file's ceiling. One missing a field or past its expiry fails the check. The ceilings file's `break_glass` key turns it on or off, and the new `ratchet_break_glass` option (default off, so a repository opts in) sets that key for a file that has none.

## [0.19.1] - 2026-11-01

### Changed

- `ratchet` names `/corrections:codify` as the source of a proposal's ratchet offer and as the skill that proposes rungs, in place of `/review:audit-enforceability`; its trigger probe and eval sample name `corrections:codify` as the competing skill.

## [0.19.0] - 2026-10-31

### Added

- A Stop hook warns when a turn ends on a changed tree whose recorded `/toolchain:check` or
  `/toolchain:lint` result is not `PASS`, naming the `FAIL`, `INCOMPLETE` or `STOPPED` line, or
  saying no result is recorded for that tree. It reads the record and runs no build, test or lint
  command. A clean tree gets no warning, and neither does a turn that changed no file and
  recorded no result.
- `/toolchain:check` and check-mode `/toolchain:lint` record their Overall line for the tree they
  ran on, through `scripts/record-result.mjs`, unless an ecosystem filter narrowed the run. A
  record counts only for that exact tree, so any later edit voids it, including an unstaged swap
  of a tracked file for a directory or a directory for a file.
- The `turn_end_result_gate` option, read from user or managed settings only: `advisory` (the
  default) warns and blocks nothing, `enforce` also blocks the stop once on a recorded `FAIL`,
  and `off` prints nothing. `enforce` never blocks on `INCOMPLETE`, `STOPPED`, a missing or
  unreadable record, or a missing git.
- A SessionStart notice names `/toolchain:check-prerequisites` when node is not on PATH, since the
  Stop hook launches through node and cannot report its own absence.

## [0.18.0] - 2026-10-31

### Added

- `/toolchain:ratchet`, moved from the review plugin, where it was /review:ratchet: holds a lint violation, suppression, performance or telemetry count at a checked-in CI ceiling that fails on a rise and is lowered as the count falls. Its new `reference/zero-entries.md` states the zero-entry rule: a baseline or allowlist that reaches zero entries is deleted in the same change, with the code that reads it and that code's tests.
- `prerequisites.json` declares Python 3 as optional for `/toolchain:ratchet`, so `/toolchain:check-prerequisites` reports it.

## [0.17.6] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.17.5] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.17.4] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.17.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.17.2] - 2026-10-20

### Fixed

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.17.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.17.0] - 2026-10-14

### Added

- Six outcome eval cases for `check` and `lint` under `evals/`, and frozen trigger-probe sets under `probes/`.

### Changed

- `check`'s body and the `check` and `lint` descriptions are shorter, and `check`'s CI-parity gate rules move to `context/gates.md`. `setup`'s description is a one-line summary, since it is user-invoked. `check` names its next step in a `## Next` section. `lint` keeps its original body, because the shorter one was not shown to hold on Sonnet.

## [0.16.1] - 2026-10-13

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- The pre-compute note points at the skills page's injected-commands section and the gather-block record, with an as-of date and recheck trigger.

### Fixed

- `/toolchain:check` no longer states that a command's whole output always returns inline; it points at the Bash tool's output-limits section and keeps the bound in the pipe.

- `/toolchain:lint` reports a missing tool as `skip (tool missing: <tool>)` and reads `INCOMPLETE` when nothing failed but an environment skip remains, matching `/toolchain:check`, so `/verification:confirm` no longer reaches `CONFIRMED` on a lint-only environment gap (#6192).

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.16.0] - 2026-10-06

### Changed

- `/toolchain:check` reports a pass that needed a retry as `PASS (flaky: N)` and names each flaky test, instead of a clean PASS. It also echoes any shuffle seed the runner printed and its slowest-tests section, or says how the project turns one on. The resolved test command is never edited to add flags.

## [0.15.2] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.15.1] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.15.0] - 2026-10-03

### Added

- `/toolchain:check-prerequisites`, a read-only report of whether the tools the plugin declares in `prerequisites.json` resolve, through the shared Node checker. `/toolchain:check` keeps the build and test run.
- `lib/prerequisites.mjs`, `lib/prerequisites.sh` and `lib/prerequisites.ps1`, the generated copies of the shared prerequisites checker.

## [0.14.1] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The `setup` skill description no longer contains angle brackets: placeholders such as `<X>` are now uppercase words. The Agent Skills spec forbids XML tags in a description, and claude.ai strips them.

## [0.14.0] - 2026-10-02

### Changed

- **`check` counts only real checks.** A syntax-only command or one that failed to start never
  counts as a pass; an ecosystem whose only filled cells are syntax-only reports "no real check
  ran". Every skip is named with its reason and a class, and only an environment skip (a missing
  tool, one too old for the check, or missing dependencies) blocks a "done" claim. The Overall line
  can read `INCOMPLETE` or `STOPPED`.
- **Missing declared dependencies are installed before a skip is reported**, only from the
  committed lockfile with install scripts disabled, using only `npm ci --ignore-scripts`,
  `uv sync --frozen --no-build --no-install-local` or `dotnet restore --locked-mode`, within the
  permission mode and never with `sudo`. Any other package manager installs nothing, and the uv
  command builds nothing at install time. A missing tool is never installed, and a run whose
  install changed the tree (status or diff) stops and reports the paths.

## [0.13.19] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.13.18] - 2026-09-28

### Changed

- **Argument hints** on `check`, `lint` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.13.17]

### Added

- **check:** the .NET context's CI-parity gates name NU1507, the restore failure a developer machine hits and CI does not. The trigger is Central Package Management plus `TreatWarningsAsErrors` on a host whose user-level NuGet config lists more than one package source. The remedy is a repo-level `nuget.config` that clears and pins the sources and maps every package to one of them. The bullet rules out `--source`, a `NoWarn` suppression, and editing the user-level config, and carries a dated basis against the two Microsoft Learn pages it restates.

## [0.13.16]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.13.15]

### Changed

- **The plugin's prose drops its em dashes.** Ten files were rewritten: this changelog, `reference/resolution-ladder.md`, `skills/setup/SKILL.md`, and the seven `skills/check/context/` ecosystem documents. Wording only, with no change to any command key, resolution order, or ecosystem detection. Em dashes inside fenced shell examples are left alone, because there they are part of a command a reader copies rather than this repository's prose. No heading changed, so no anchor moved. The released sections corrected in place are 0.13.6, 0.13.3, 0.13.1, 0.13.0, 0.12.1, 0.12.0, 0.11.2, 0.11.0, 0.10.2, 0.10.1, 0.10.0, 0.9.0, 0.8.0, 0.7.0, 0.6.0, 0.5.2, 0.5.0, 0.4.3, 0.4.2, 0.4.1, 0.4.0, and 0.1.0: their wording changed, their facts did not.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`.** The gate now defends `CHANGELOG.md`, `reference/resolution-ladder.md`, every `skills/*/SKILL.md`, and the `skills/check/context/` tree, so a reintroduced em dash fails a lane rather than waiting for the next audit.

## [0.13.14]

### Changed

- **check, lint:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.13.13]

### Changed

- **check:** the description now names Go among the auto-detected ecosystems, matching the body
  and the bundled defaults; the opaque multi-tool `check-cmd` rule and the opt-in skip cells state
  the current rule without "as before" phrasing or a word-count ceiling; the gate reachability
  bullet drops its design-decision preface; the atomicity gotcha drops the maintainer scope note;
  the `nuget-lockfile-drift` example points at the contract's examples by URL instead of a
  repository-relative path.
- **check context files:** `dotnet.md` drops the forward references to an uninstalled
  `dotnet-msbuild` skill family; `powershell.md` merges the two `-notlike` bullets into one;
  `python.md` drops the `encoding='utf-8'` authoring rule; `typescript.md` drops the bare-`npx`
  program-spawn note; `bash.md` drops the diagnosis coaching from the CI-environment caveat.
- **lint:** the multi-tool `check-cmd` rule and the opt-in skip cell state the current rule
  without "as before" phrasing or a word-count ceiling; the two-mutators paragraph drops the
  sibling-plugin precedent sentence.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.13.12]

### Fixed

- **`check`, `lint`:** the git pre-compute lines moved out of `## Pre-computed context` into a
  "Repository context. Gather first" body section of individual Bash calls, one command per call,
  each `head` bound kept inside its command and a failure read as an unknown value. The harness
  composes a skill's whole pre-compute block into one shell invocation, and a worktree-isolated
  session refuses a git-bearing compound command, which blocked these skills from loading inside a
  worktree. Same shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where
  they were.

## [0.13.11]

### Changed

- **setup:** after a team-layer write, re-run the tracked-file pair
  (`git check-ignore -v` no match AND `git ls-files --error-unmatch` exit 0).
  Non-zero `ls-files` means written but untracked: commit it to share with
  the team, never success.

## [0.13.10]

### Changed

- `setup` (and the README/reference docs) now recommend config-cascade's mandated recursive `.claude/**/*.local.*` gitignore line for personal overlays instead of a narrow or bespoke spelling (#3582, customization-consistency Phase 1a).

## [0.13.9]

### Fixed

- **Default-branch detection snippet escaped against argument substitution.** The fenced bash in
  `check` and `lint` carried awk `$0` and `$2`. Skill argument substitution rewrites `$<digit>`
  placeholders anywhere in a skill body (0-based), so `/toolchain:lint dotnet` turned `seen[$0]`
  into `seen[dotnet]` in the loaded snippet, and a third argument corrupted the ls-remote fallback.
  Both are now written `\$0` / `\$2`, which render back to `$0` / `$2` at load with or without
  arguments (verified empirically on Claude Code 2.1.251).

## [0.13.8]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.13.7]

### Changed

- **Authoring-doctrine pass over `skills/check/SKILL.md`, `skills/lint/SKILL.md`.** Fixed pointers and cross-references that did not resolve; a recap that had drifted from the source it cites. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.13.6]

### Changed

- **`check`'s .NET gotcha scopes the `--project` requirement to the opt-in MTP runner.** Under VSTest, still the .NET 10 default, a bare positional project path is accepted. The rejection only occurs under Microsoft.Testing.Platform (enabled via `global.json`/`dotnet.config`). `--project` works in both, so the recipe still prefers it (re-checked against Microsoft's dotnet-test docs, 2026-08-26). From the repo-wide derivability/point-dont-copy audit (PR #3387).

## [0.13.5]

### Changed

- **Instruction-surface de-slop (#2891, toolchain cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.13.4]

### Changed

- **setup:** normalized restated setup-contract prose (preamble, probe-ladder
  opening, never-writes boundary, and/or headless-reconfigure recipe as present) to the
  canonical fleet wording, keeping the operable text inline with a provenance-only citation
  (whole-repo extract-ssot batch, #2698).

## [0.13.3]

### Changed

- **One composition pointer names the Skill tool (#3002).** `check`'s "To run lint-only checks"
  bullet, now matching its "To run full verification" sibling, which already named the tool.
  `lint`'s quick-feedback / before-committing pair stays as prose: it sits directly under that
  skill's own `| Skill | What it runs | Speed |` comparison table, is human-facing positioning
  rather than a chain, and its first clause names `/toolchain:lint`, the skill the sentence is
  written in, which no skill invokes on itself. Wording only; the resolution ladder and the
  surfaces each skill owns are unchanged.

## [0.13.2]

### Changed

- **Explicit `disable-model-invocation` on `check` and `lint` (#2968).** Both skills now state the
  invocation mode the harness already applied for an absent key (`false`), so the choice is
  auditable and gated by `skill-quality:check` check 24. No behavior change. Rubric:
  `docs/conventions/invocation-mode/README.md`.

## [0.13.1]

### Changed

- **README de-duplicated toward its authoritative sources.** A repo-wide derivability audit (#2695)
  spot-tested the README and found it stale where it diverged from code. Its closed ecosystem list
  named six ecosystems while `/toolchain:check` supports more (including `go`). The README now
  defers behavior, flags, and the current ecosystem surface to each skill's `SKILL.md` and the
  ecosystem-commands convention instead of restating them, keeping purpose, skill roles, install,
  configuration, and license.

## [0.13.0]

### Added

- **`/toolchain:lint --code-fix`: gated semantic lint autofixes.** New optional ecosystem key
  `code-fix-cmd` (ecosystem-commands contract 1.3.0) holds code-changing autofixes. The skill emits
  a plan, then requires interactive confirmation or `--yes` (non-interactive without `--yes` stops
  after the plan). `--dry-run` always stops after the plan. A default **file-cap of 40** scoped files
  stops over-broad applies unless `--all-files` is passed. After an apply, surface `git diff --stat`.

### Changed

- **`--fix` is format-only.** Bundled portable defaults split format from code-fix:
  - python: `fix-cmd` → `ruff format <files>`; `code-fix-cmd` → `ruff check <files> --fix
    --no-unsafe-fixes --unfixable F401` (matches the `python-format` hook's F401 guard)
  - go: `fix-cmd` → `gofmt -w <files>`; `code-fix-cmd` → `golangci-lint run --fix <files>`
    Go format/code-fix substitute **only `*.go` paths** (never `go.mod`/`go.sum`) and invoke
    `golangci-lint run --fix` once per package directory so multi-package changes do not hit
    `named files must all be in one directory`.
  - typescript: `fix-cmd` → `biome format --write <files>`; `code-fix-cmd` →
    `biome check --write <files>`
  Ecosystems that were already format-only (dotnet, bash, markdown) are unchanged. Consumer
  overrides that still put code-changing verbs in `fix-cmd` keep that behavior under `--fix`;
  prefer migrating them to `code-fix-cmd`. Closes #2649.

## [0.12.1]

### Changed

- **`/toolchain:check` and `/toolchain:lint` now carry `Use when:` trigger phrasing.** `check`
  stated its phrases as "Use after any code edit or for 'does it compile' / 'run tests' checks".
  The two phrases are preserved verbatim and now lead, joined by `'build it'`, `'run the tests'`,
  `'does this still build'` and `'check it'`. `lint` had no typed phrase at all ("Use for quick
  lint/format feedback during development"), and now leads with `'lint this'`, `'run the linter'`,
  `'format check'`, `'fix the formatting'`, `'is this formatted right'` and
  `'run prettier/ruff/eslint'`.

## [0.12.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.11.2]

### Fixed

- **The documented pyright prerequisite now matches what `/toolchain:check` actually does.**
  `context/python.md` claimed that a ruff-configured project with pyright absent reports a
  whole-ecosystem missing-tool `skip`. It does not: the preflight probes `uv`, the runner every
  python command is invoked through, and never probes pyright, so with `uv` installed nothing
  skips. The two ruff commands run and pass, `uv run pyright` then exits 2 (`Failed to spawn` /
  `program not found`, reproduced locally), and the Lint cell reports `FAIL`. The doc now states
  that outcome and names both remedies: install pyright alongside ruff, or drop it by overriding
  `check-cmd` in the consumer's own `.claude/ecosystems/python.yaml`. `skills/check/SKILL.md`'s
  missing-tool and `check-cmd`-atomicity gotchas gained the matching clause, so the cross-ecosystem
  rule and the python page no longer contradict each other. Docs-only; no runtime behavior change.
- **The tool-presence rule now says the same thing in every place that states it.** These skills are
  the executable instructions, so a rule worded three different ways is a real classification fork:
  `skills/lint/SKILL.md` said "verify **tools** on `PATH`" and listed missing tools as a `skip` edge
  case, which invited probing `pyright` and reporting `skip` for the very environment
  `context/python.md` now documents as a `FAIL`. Both skills' normative statements are scoped
  explicitly to the tool an ecosystem's commands are invoked through, so an identical environment
  can no longer be classified differently depending on which skill the agent read.
- **`context/bash.md` gained the note its own ecosystem needed.** The atomicity gotcha names bash's
  `shellcheck … && shfmt -d <files>` as the parallel case, but only python documented the
  consequence. A project with ShellCheck present, shfmt absent, and the `.editorconfig` opt-in met
  hits the identical outcome, and now says so.

## [0.11.1]

### Changed

- **`/toolchain:check` report-results template now illustrates the aggregated multi-root gate
  failure format.** §3's `## Build Results` example previously showed only a single-invocation
  `Gates:` line; §2's "Outcome" bullet already stated the aggregation rule in prose (one line per
  gate name, `FAIL` if any invocation failed, each failing invocation's output shown below labeled
  by its execution root) but had no worked anchor. Added a second illustrative block showing that
  shape, with the `Gates:` paragraph now citing §2 "Outcome" by name. Docs-only, no runtime behavior
  change. Follows the ecosystem-commands convention bump to 1.2.1, which adds the companion worked
  `run-from: repo-root` example (`proto-gen-freshness` in `examples/go.yaml`). Closes #1462,
  deferred from #1460's review (itself closing #1361).

## [0.11.0]

### Added

- **`gates[].run-from` execution-scope override for `/toolchain:check`.** A CI-parity gate declared
  under a `project-discovery` ecosystem (`go`, `python`, `typescript`) previously always ran once per
  discovered project root, correct for a per-project gate (`go-mod-tidy-drift`) but wrong for a
  repo-wide gate (protobuf generation, schema freshness), which ran redundantly or failed in roots
  lacking its config. `run-from: repo-root` forces a single run from `$REPO_ROOT` instead; omitting
  the key preserves current per-project behavior exactly. A gate that still runs multiple times now
  reports one aggregated outcome line per gate name (`FAIL` if any invocation failed), with each
  failing invocation's output labeled by its execution root. Follows the ecosystem-commands
  convention bump to 1.2.0. Closes #1361, deferred from #1020. Under `run-from: repo-root`,
  `<files>` expands to the full ecosystem-scoped changed-files set and `<project-dir>` is undefined.
  A gate `cmd` using it there is reported as a `FAIL` naming the unresolvable placeholder, never
  guessed at.

## [0.10.2]

### Changed

- **`/toolchain:check` §2 Reachability bullet now states the settled cross-ecosystem-trigger
  pattern.** A gate's `trigger-globs` narrows a run *within* its already-affected ecosystem and never
  selects an ecosystem under auto-targeting. That subordinate model was already the implemented
  behavior (#1020) but was left as an open design question in the schema and skill docs. Decided by
  #1339: the docs now state explicitly that a consumer with a cross-ecosystem gate trigger (e.g. a Go
  gate keyed off `*.proto`) adds the trigger pattern to the ecosystem's own `globs` to make it
  auto-targeting-visible. Docs-only; no runtime behavior change; `ecosystem.schema.json`'s
  `trigger-globs` description bumped to convention v1.1.1 in lockstep (docs/conventions/
  ecosystem-commands/CHANGELOG.md).

## [0.10.1]

### Fixed

- **`pyrightconfig.json` added to the python ecosystem detection `globs`.** A standalone
  pyright-config-only change (`reference/ecosystems/python.yaml` `globs` previously covered only
  `*.py`/`pyproject.toml`/`uv.lock`) is now auto-detected as python-affecting by `/toolchain:check`
  and `/toolchain:lint` local runs, closing a coverage gap versus CI.
- **python `opt-in` reduced to its single gating condition.** The trailing semicolon-separated
  pyright-mode clause structurally resembled the multi-clause per-tool `opt-in` form (per the
  ecosystem-commands contract), risking a misread of python's single-condition (ruff config) gate as
  multi-condition. The descriptive pyright-mode note is unchanged and already lives in the check
  skill's `context/python.md` gotchas (single source of truth).
- **pyright documented as a hard prerequisite of the python default once ruff opts the ecosystem
  in.** `context/python.md` now states that pyright shares the compound `check-cmd` with ruff and
  tool presence is evaluated per ecosystem, so a ruff-configured project with pyright absent reports
  a whole-ecosystem missing-tool `skip` (dropping ruff coverage) rather than skipping pyright alone.
  Install pyright alongside ruff. Follow-ups from PR #859 review, batched via #657 sweep; closes #1017.

## [0.10.0]

### Added

- **Resolved `gates` arrays now execute in `/toolchain:check`.** The ecosystem-commands
  `gates` array (`name`/`cmd`/`trigger-globs`/`remediation`) was resolved as part of each
  ecosystem's command surface but never invoked by any workflow step. A bundled or
  consumer-declared gate was inert. `check/SKILL.md` §2 now iterates each affected ecosystem's
  resolved `gates` after build → test → lint: under auto-detection a gate fires when a changed file
  matches its `trigger-globs` (full changed-files set) or unconditionally when `trigger-globs` is
  omitted, and under an explicit `/toolchain:check all` or `/toolchain:check <ecosystem>` every
  gate of a selected ecosystem fires regardless of `trigger-globs` (so full-repo verification on a
  clean tree cannot pass a committed-but-untidy `go.mod`),
  runs independent of the build/test/lint short-circuit, reports `skip` when the tool is missing or
  its version is verified below the gate's documented floor (an environment capability gap is not
  project drift: a Go 1.22 toolchain skips `go mod tidy -diff` instead of failing every `*.go`
  change, while an unexplained rejection such as a typo in a consumer's `cmd` still fails), and on
  failure surfaces `remediation` and flips Overall to `FAIL`. A gate executes from the same
  location the ecosystem's own build/test/lint use: once per resolved `<project-dir>` for a
  `project-discovery` ecosystem, from the `anchor`'s directory otherwise. The bundled
  `go.yaml` `go-mod-tidy-drift` gate therefore runs from each `go.mod` root in a monorepo rather
  than only `$REPO_ROOT` (a repo-root-only `go mod tidy -diff` falsely fails when the sole module is nested
  and misses drift in nested modules). `go.yaml`'s `go-mod-tidy-drift` bundled default and a
  consumer's `nuget-lockfile-drift`-shaped gate now actually run. The prior path is additive, not
  replaced: CI-parity gates documented in the consuming project's own `CLAUDE.md`, rules, or
  commands reference still run under the same fire/report/verdict rules, so no consumer
  has to migrate to keep them. `lint` is unchanged. Gates are CI-parity checks beyond lint's fast
  build-free path. Closes #926.

## [0.9.0]

### Added

- **`lychee-offline` added to the `cross-cutting` ecosystem default.** The bundled
  `reference/ecosystems/cross-cutting.yaml` `check-cmd` now runs `lychee --offline --no-progress
  './**/*.md'` alongside `typos`/`gitleaks`/editorconfig-checker, checking on-disk link/anchor
  integrity, network-free (`--offline` skips external URLs; only local file and fragment targets
  are verified).
  Opt-in follows the same per-tool-config pattern as the existing cross-cutting tools: an optional
  `lychee.toml` at repo root customizes the ruleset (exclusions, fragment-check mode), absent means
  lychee's own defaults. `install-hint` gains the `lycheeverse.lychee` winget package / `lychee`
  brew formula. Per epic #830 ("lint/static-analysis gap closure"), sub-issue #833.

## [0.8.0]

### Added

- **`go` ecosystem batch default** (`build-cmd: go build ./...`, `test-cmd: go test ./...`,
  `check-cmd`/`fix-cmd: golangci-lint run [--fix] ./...`, `project-discovery: ["go.mod"]` for
  nested-module coverage, a `go-mod-tidy-drift` gate via `go mod tidy -diff`) added to
  `reference/ecosystems/go.yaml`, closing the Go toolchain CI/local-parity gap. Gated behind an
  `opt-in` key (`.golangci.yml`/`.golangci.yaml`/`.golangci.toml`/`.golangci.json` presence).
  Empirical check: golangci-lint v2 with no config file still applies its own fixed "standard"
  linter preset unconditionally, the same imposed-unconfigured-opinion risk the 0.6.0 dotnet gate
  addressed.
- `context/go.md` reference file: Go-specific gotchas (`./...` module-boundary behavior,
  golangci-lint's home-directory config fallback, `go mod tidy -diff`'s Go 1.23+ requirement).
- `docs/conventions/ecosystem-commands/examples/go.yaml` worked-example fixture.
- `go`/`golang` added to `/toolchain:check` and `/toolchain:lint`'s covered-ecosystem lists and
  alias tables.

## [0.7.0]

### Added

- **`pyright` added to the bundled Python ecosystem default's `check-cmd`.** Local `/toolchain:check`
  now runs `uv run pyright` alongside the existing ruff lint/format check, closing the gap where CI
  gated pyright but the local batch was ruff-only. Rung-4 fallback only. A consumer's own
  `.claude/ecosystems/python.yaml` overrides `check-cmd` key-by-key and is unaffected. `fix-cmd` is
  unchanged (pyright has no fix mode). `context/python.md` documents the default standard-mode gotcha
  for untyped projects.

## [0.6.0]

### Added

- **dotnet ecosystem `opt-in` key** (`.editorconfig` with a `[*]` or C#-glob
  section, walked from the changed file up to the repo root or a
  `root = true` marker, whichever comes first). This closes the one
  lint-bearing ecosystem gap where a config-presence opt-in didn't exist.
  Empirically verified against dotnet SDK 10.0.302: a universal `[*]` section
  governs `dotnet format`'s output on `.cs` files just as a `[*.cs]` section
  would, a `.editorconfig` with only unrelated globs has zero effect, and a
  nested `root = true` marker genuinely stops EditorConfig discovery before
  it reaches an outer section.
- **`/toolchain:check` now honors `opt-in`** for the lint phase, which it
  never did before. `dotnet format --verify-no-changes` ran unconditionally
  whenever `.cs`/`.csproj`/etc. files changed, regardless of whether the repo
  configured any style/analyzer preferences. Build and test are unaffected;
  only the lint phase is gated. This binary run/skip treatment applies to
  single-condition ecosystems (dotnet, python); multi-tool ecosystems whose
  `opt-in` bundles several sub-tools into one opaque command string (bash,
  cross-cutting) are unchanged from prior behavior. A bundled command
  cannot be partially suppressed, a known limitation documented in
  `check/SKILL.md`'s Gotchas.
- **Visible `skip (opt-in unmet: ...)` status** in both `/toolchain:check`
  and `/toolchain:lint` results tables. A single-condition ecosystem whose
  `opt-in` isn't met is now reported, not silently dropped from output as
  it previously was in `/toolchain:lint` for every opt-in-bearing ecosystem.

### Fixed

- dotnet's lint/format check no longer imposes Roslyn's built-in formatting
  defaults on a repo that never configured `.editorconfig`/analyzer
  preferences, matching the same "never impose an unconfigured opinion"
  posture already applied at the hook layer by `python-format`/`spelling`.

## [0.5.2]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.5.1]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.5.0]

### Removed

- **`/toolchain:setup` no longer offers the topic-docs concern file, which moves to the lifecycle
  plugins that own it.** Setup step 6 wrote `.claude/topic-docs.yaml`, a consumer config resolved by
  the `implementation` and `verification` plugins for artifact placement; no `/toolchain:*` skill reads
  it, so this build/test/lint plugin was writing another plugin's consumer config. Setup is now scoped
  solely to the ecosystem command surface it owns (the tracked `.claude/ecosystems/*.yaml` files):
  `check` no longer reports the topic-docs concern and `apply` no longer offers it, and the orphaned
  `reference/topic-docs.md` binding that only step 6 read is removed. Three lifecycle plugins now offer
  the shared concern file from their own setup: `/discovery:setup`, `/planning:setup`, and the new
  `/verification:setup`. Each does so independent of whether the others are installed. Closes #263.

## [0.4.3]

### Changed

- **Presence-gated `dotnet-msbuild:*` build-diagnostics references in `context/dotnet.md` reframed as
  .NET-ecosystem forward references.** The `## Marketplace plugin skills for build diagnostics (invoke
  only when installed)` list gains a lead-in that frames its `dotnet-msbuild:*` skills as applicable
  when your stack is .NET and as forward references to the planned `dotnet-*` plugin family, invoked
  only when the plugin is installed, otherwise falling back to the section's own prose remediation and
  binlog gotcha (the generic path stays first-class). Framing only: no skill reference was removed,
  renamed, or genericized, and no command string was altered. Aligns this file with the presence-gated
  forward-reference convention the merged `testing` (#491) and `verification` (#526) siblings adopted,
  per the ratified #412 disposition. Addresses #412; the sibling `implementation` finding (#405) tracks
  the same pattern separately.

## [0.4.2]

### Fixed

- **Remote selected from those present, not assumed `origin`.** The clean-working-tree branch-diff
  fallback in `/toolchain:check` and `/toolchain:lint` resolved the remote from the current branch's
  `branch.<name>.remote`, but when that was unset (an unpushed feature branch) it forced `REMOTE=origin`
  unconditionally. In a clone made with a differently named remote (`git clone -o vendor`) that has no
  `origin` and no pushed upstream, `origin` does not exist, so `git symbolic-ref refs/remotes/origin/HEAD`
  and every subsequent probe failed and the branch diff was skipped ("branch diff unavailable"). The
  `origin` fallback the 0.4.1 note claimed "still resolves" a `git clone -o vendor` did not hold for the
  not-yet-pushed case. Both call sites now probe candidate remotes in priority order and select the
  first whose default branch resolves to a locally available `refs/remotes/<remote>/<branch>` tracking
  ref. The order is the branch's tracking remote, then `origin` if present, then the rest. This also skips a remote
  that was added but never fetched (whose `git ls-remote` default-branch query succeeds over the network
  but leaves no local ref for `git merge-base`) in favor of a later remote that has one, rather than
  committing to the alphabetically first remote and bailing. The common tracking-remote case still
  short-circuits on the first candidate with no extra network calls, and detection still degrades
  gracefully (skips the branch-diff path) when no candidate yields a local default branch. Candidate
  remote names are option-parse-safe: the tracking-ref checks use the fully-qualified
  `refs/remotes/<remote>/<branch>` form and the `git ls-remote` probe passes `--end-of-options`, so a
  Git-legal remote whose name begins with a dash (`git clone --origin=-x`) is not misparsed as a command
  option and skipped. A cross-plugin shared default-branch helper remains the broader fix tracked by
  #436/#442.
- **Remote-prefix strip no longer breaks on `#` in a remote name.** The default-branch resolution
  stripped the `$REMOTE/` prefix with `sed "s#^$REMOTE/##"`, whose `#` delimiter collides with a
  `#` in the remote name (a Git-legal character), corrupting `DEFAULT_BRANCH` and silently skipping
  the branch diff. Both call sites now strip the prefix with the `${DEFAULT_BRANCH#"$REMOTE/"}`
  parameter expansion, which treats the remote name literally regardless of its characters.

## [0.4.1]

### Fixed

- **Default branch resolved by detection, not assumption.** The clean-working-tree branch-diff
  fallback in `/toolchain:check` and `/toolchain:lint` carried a bare `<default-branch>` placeholder
  with no resolution guidance, so the model would likely guess `main`/`master`, a baked repo
  assumption the convention-resolution discipline forbids. Both call sites now resolve the tracked
  remote (`branch.<name>.remote`, falling back to `origin`, never a hardcoded remote name, so a repo
  cloned with a different remote name still resolves), then the default branch via
  `git symbolic-ref --short refs/remotes/$REMOTE/HEAD` (with the `$REMOTE/` prefix stripped), falling
  back to a `git ls-remote --symref "$REMOTE" HEAD` query of that remote's own default branch, matching
  the infer-don't-guess discipline applied elsewhere. The resolution is now an explicit
  assignment that runs before `git merge-base` consumes it (previously it was descriptive prose,
  leaving `$DEFAULT_BRANCH` unset so the documented command expanded to `git merge-base "" HEAD`);
  `merge-base` runs against the remote-tracking ref `$REMOTE/$DEFAULT_BRANCH`, which resolves in a
  clean checkout without a local branch of that name. When no default branch resolves, the
  branch-diff path is skipped rather than guessed.

## [0.4.0]

### Changed

- **`/toolchain:setup` adopts the uniform setup contract** (fleet conformance wave), delivering the
  `apply` action the 0.3.0 topic-docs note recorded as the contract's follow-on. The skill now splits
  into a read-only `check` action (default) and an `apply` action that infers and writes the tracked
  config. `check` reports which ecosystems are configured, each one's resolved build/test/lint command
  surface, and the topic-docs concern file. It validates the tracked
  files against the contract's `ecosystem.schema.json`, treats an unconfigured ecosystem as INFO
  (the bundled rung-4 default resolves) and FAILs only a configured-but-broken file (schema-invalid,
  or excluded by `.gitignore`). The
  previous interview (infer per-ecosystem commands, write `.claude/ecosystems/*.yaml`, offer
  `.claude/topic-docs.yaml`) becomes `apply`'s interview path; `apply <ecosystem>` scopes the run to
  one ecosystem and writes an unambiguous inference non-interactively. The per-ecosystem inference,
  schema conformance, overlay convention, and topic-docs handling (including the deferred GitBook
  backend) are preserved unchanged.

## [0.3.0]

### Changed

- Adopt topic-docs contract 2.0.0 (visibility semantics): `reference/topic-docs.md` clarifies the
  contract's visibility mechanisms are consumer-repo root materializations outside the concern
  file's schema, and `/toolchain:setup` does not write them today (a setup-skill apply action is
  the contract's recorded follow-on).

## [0.2.0]

### Changed

- **BREAKING: `/toolchain:build` renamed to `/toolchain:check`.** The skill runs build + test + lint
  as a deterministic pass/fail gate, and per the marketplace naming grammar `check` = gate; "build"
  is also a null phase for several covered ecosystems (Python, Markdown). The skill directory,
  frontmatter `name`, and every repo-wide reference move together; no `renames`-map entry is added
  (clean breaking change while the marketplace is settling). Invoke `/toolchain:check` where you
  previously invoked `/toolchain:build`; behavior, arguments, and the resolution ladder are unchanged.

## [0.1.1]

### Fixed

- **`/toolchain:setup` reports `vault_backend: gitbook` as deferred and non-writable.** Offering
  or preserving the key now cites the ADR
  (`docs/adr/0001-defer-gitbook-as-knowledge-vault-backend.md`) and states that durable writes still
  target `docs`; the skill never configures or tests a GitBook API, MCP, or Git Sync writer.

## [0.1.0]

### Added

- Initial release. Three skills extracted from the `implementation` plugin (skill names unchanged):
  `/toolchain:build` (polyglot build + test + lint for changed files, resolved through the four-rung
  ecosystem-commands ladder), `/toolchain:lint` (lint + format only, plus the `yaml` and `cross-cutting`
  surfaces), and `/toolchain:setup` (re-runnable writer of the tracked `.claude/ecosystems/*.yaml`
  command config and the offered `.claude/topic-docs.yaml` concern file).
- Bundled reference: the resolution ladder, the schema-conformant per-ecosystem portable defaults under
  `reference/ecosystems/`, and the plugin-local `reference/topic-docs.md` binding that `/toolchain:setup`
  reads to offer the topic-docs concern file.
- Cross-plugin references to the `verification` plugin's `/verification:confirm` are informational and
  degrade gracefully. This plugin never hard-depends on any other plugin.
