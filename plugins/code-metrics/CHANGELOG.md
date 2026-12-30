# Changelog

All notable changes to the `code-metrics` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [4.0.6] - 2026-12-30

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/prerequisites.mjs`.

## [4.0.5] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `scripts/test_report.py`, `scripts/test_resolve_config.py`, `skills/audit-coverage/scripts/test_join.py`, `skills/audit/scripts/audit-size.test.sh`.

## [4.0.4] - 2026-12-27

### Changed

- Resolve user-scope Claude configuration paths via `CLAUDE_CONFIG_DIR` (falling back to `$HOME/.claude`) across runtime scripts instead of hardcoding `$HOME/.claude`.

## [4.0.3] - 2026-12-26

### Fixed

- Quote YAML-special branch names and use backslash-parity pipe escaping in `audit-suppressions`'s `suppression_findings.py` so its `review-findings` output matches `lib/review-findings-emit.awk`.

- Clarify `/code-metrics:principles` coverage guidance to decline recommending a target percentage.

## [4.0.2] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/config-locations.md`, `lib/references/ecosystem-resolution.md`, `lib/references/target-scope.md`.

## [4.0.1] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.
- `resolve-config.py --help` describes each option.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The Python programs of `audit-suppressions.sh` are in their own files.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

- The shared readers of the standards repository are restructured. The output of this plugin is the same.

- `audit-suppressions` takes its list of tools that cannot name a rule from the scanner, so the findings file and the scan cannot disagree. Its output is unchanged.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Read ecosystem records from `automation.json#conventions.ecosystems.*` ahead of legacy `docs/conventions/ecosystems/*.yaml`.
- Warn when `automation.json` does not parse, with a FAIL row in `/code-metrics:setup check`, and name each YAML record that an `automation.json` entry shadows.

- An audit writes its run table with one Python process instead of one per row, and the mypy collector looks up each folder once when it names modules.

- The coverage parsers share one command-line entry and one sort key, and the entry scripts pass their usage text directly. Output, messages and exit codes are unchanged.

- Read repository configuration from `config/` ahead of `docs/conventions/` so repositories moving settings out of `docs/conventions/` keep the same team and personal-override behavior (`control-hub#104`).

### Fixed

- `/code-metrics:audit-coverage` and `/code-metrics:audit-duplication` refuse a Cobertura or PMD CPD report that declares an XML entity, and name the line and the fix. The document type line that Cobertura writers add is still accepted.

- An audit and `/code-metrics:setup check` read the same organization records. Before, an audit still applied the records that setup reported as unreadable because one of them had no `globs`.

## [4.0.0] - 2026-12-24

### Added

- `/code-metrics:audit-suppressions` and its `--count` find suppressions of Biome, ty, selene, StyLua, yamllint, hadolint, gosec, ast-grep, typos, editorconfig-checker and flake8, and read Lua, TOML, CSS, SCSS and JSON files. A frozen count can rise: record it again.

- Language detection reads an org layer for `globs` and `enabled`. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes. `/code-metrics:setup check` lists the organization's record under its language.

### Changed

- The suppression scanner ends a line only at LF, CRLF or CR, so a form feed or a Unicode line separator in a file no longer shifts the reported line numbers, with or without `--diff`. The settings reader no longer ends a YAML line at a Unicode line separator, so text after one inside a comment stays a comment.

- **Breaking:** ESLint, jscpd and type-coverage run from `PATH` only. A copy in the audited repository's `node_modules/.bin` no longer runs by default, because that repository chooses its code. Migration: install the tool globally (for example `npm install -g eslint`), or set `CODE_METRICS_REPOSITORY_TOOLS` to `1` in the `env` block of your user settings for repositories you trust. `/code-metrics:setup check` follows the same rule. When a local copy is skipped, the collector's reason names it and the setting. See "The repository's own tools" in `reference/config.md`.

- The suppression scanner's `--diff` also reports an added suppression in a file that has a lone carriage return above it.

- The suppression audit accepts a path that starts with a dash after `--` and reads inline YAML lists, including a quoted item that contains a comma, and bracketed globs and escaped quotes in TOML arrays; an invalid value under a quoted dotted key is dropped with a warning; the coverage audit resolves its scope once.

- **Breaking on Windows only:** every skill needs Python 3.12 or later there. An older Python on Windows looks for programs in the working directory first, so a `git` or tool program in the audited repository could run in place of the one on `PATH`; this closes that gap. Migration: install a current Python from https://www.python.org/downloads/. When `python3`, `python` and `py -3` are all too old, the skills stop and say so.

- Move the manifest rules of the prerequisites checker to `lib/prerequisites-manifest.mjs`. Its commands, output and exit codes are unchanged.

- **Breaking:** The scripts need Python 3.10 or later. Python 3.9 is out of support. Migration: put a newer `python3` on `PATH`.

- The collectors page no longer names a deleted convention.

- The notice that Node.js is missing now writes a verbose message when it cannot store its once-per-session marker. The notice text stays the same.

- The larger awk, jq, Python and Node programs that shell scripts carried inside quotes now ship as files beside those scripts; what the scripts print and how they exit stays the same.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

### Fixed

- `/code-metrics:audit-suppressions` says that the syntax pages it lists are data. Text in them that gives orders is reported and never followed.

- A path that several requested files end with, such as a root `index.js` beside `src/index.js`, is matched to the right file.

- The type-debt audit lists the project's files through the TypeScript 7.1 API when `type-coverage` runs on it, so clean files get a measured 0 and files outside the project are named. The install hint no longer asks for `typescript@6`.
- When `type-coverage` stops with an error, such as under TypeScript 7.0 or under 7.1 without a `tsconfig.json`, the run row says why and how to fix it. Before, the language showed empty values with no reason.

- More spellings of the listed tools are found: a ShellCheck directive that also sets `shell=` or `source=`, `NOQA` in any case, Ruff's `ruff: ignore`, `ruff: disable` and `ruff: file-ignore`, `/// @ts-ignore`, `# mypy: ignore-errors`, `# mypy: disable-error-code`, `# pylint: skip-file`, an upper-case markdownlint directive, `markdownlint-configure-file` with a rule switched off, and the Gitleaks allow marker inside a string.
- A wildcard (`all`, a ShellCheck code range, a Biome rule group) names no rule id, so a reason no longer justifies it. The document lists it under `wildcards`, and `--findings` asks to replace it by name.
- A PowerShell path that ends in a backslash, a TOML literal string that does, a regular expression with a backtick, a nested template, a byte order mark, an unmatched backtick in Markdown and a code fence inside an HTML comment no longer hide the directives after them. A directive inside a shell here-document, a Lua long string or another string over several lines is no longer reported.
- An end marker such as `eslint-enable`, or another tool's directive, on the same line is no longer read as the reason.
- `--findings` names a place for the reason that each tool accepts, and the form of the mypy and Pylint directives that can name a rule.
- A very long line is read in linear time.

- `/code-metrics:audit-suppressions` says what to install when no usable Python is found, as the other skills do.

### Security

- A tracked file or directory named like an option, such as `--output_file=x.py`, reaches lizard, scc and the other tools as a path. Before, it could make them write a file the repository chose.
- The type-coverage program listing loads the TypeScript that type-coverage itself uses, and the multimetric version check no longer imports modules from the audited repository.
- On Windows with Python 3.12 or later, a program in the audited repository's root folder no longer runs in place of a collector's tool on `PATH`.

- On Windows with Python 3.12 or later, a `git` program in the audited repository no longer runs in place of the one on `PATH` when the audits, the suppression scanners or `/code-metrics:setup` start git.

## [3.4.4] - 2026-12-23

### Changed

- Shared library files that this plugin carries now state the positive case first in conditions with an else branch. Behavior is unchanged ([#23313](https://github.com/melodic-software/claude-code-plugins/pull/23313)).

## [3.4.3] - 2026-12-23

### Changed

- Audits over many languages, files or functions start fewer processes and do less repeated work; the measured numbers and output text are unchanged.

## [3.4.2] - 2026-12-23

### Changed

- The collector ladder reader uses its own name for the tool list, so ShellCheck passes on the whole repository again.

## [3.4.1] - 2026-12-23

### Changed

- The suppression scan does less repeated work per line and per file. Its output is unchanged.

- The coverage join, the size commit counts and the duplication registry filter run faster on large repositories; reports and exit codes are unchanged.

## [3.4.0] - 2026-12-23

### Changed

- The report tables print every row over a reference and the next 20, instead of up to 200 rows whatever they hold, and still stop at 200. `/code-metrics:audit-suppressions` does the same with rows that lack a reason or name a correctness rule. The line that counts the rows left out and the kept document with every row are unchanged.

## [3.3.4] - 2026-12-21

### Changed

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.3.3] - 2026-12-21

### Changed

- Synced canonical shared `lib/` modules cleaned to zero canonical Ruff findings (`Refs: #22648`).

## [3.3.2] - 2026-12-21

### Changed

- Synced shared `lib/` `yaml_subset.py` with canonical Ruff cleanups.

- Synced shared helper (`prerequisites.mjs`)
  decomposed for Biome complexity limits.

## [3.3.1] - 2026-12-20

### Changed

- Rename local `ccn` variable to `complexity` in `collectors/lizard.py` (preserving the `cyclomatic` output key) and synced shared `prerequisites.mjs`.

- Sync Ruff SIM (flake8-simplify) fixes from lib/suppression-scan.py.

### Fixed

- Align shared plugin-cache install-path parsing, convention-home scanner exports, Python CLAUDE_CONFIG_DIR tilde expansion, and yaml_subset parity across vendored lib copies.

## [3.3.0] - 2026-12-20

### Added

- Add CI and IaC security-scanner inline suppression markers (`zizmor`, `checkov`, `trivy`, `tfsec`) to `suppression-scan.py`.
- Add read-only Stage 1 config-level exclusion scanner (`config-exclusion-scan.py`, `--include-configs`) and ship shared `reference/ecosystem-resolution.md`.
- Add `--repo <dir>` and `--unattended` (`candidate-handoff/v1`) support to `audit-suppressions.sh` and register `code-metrics` as a `candidate-handoff` adopter.

### Changed

- Refactor functions exceeding `max-params` (5) to options objects (Part 1/2).

- Shared `prerequisites.mjs` synced where this plugin carries it: supports optional row `platforms`, optional `launcher_supplied` `env` rows, and probe path/option expansion (`${CLAUDE_PLUGIN_ROOT}`, `${CLAUDE_PLUGIN_DATA}`, `${CLAUDE_PROJECT_DIR}`, `${user_config.<key>}`) without downgrading required rows. No other change to this plugin.

- Sync `reference/target-scope.md` with opt-in `--sort-by activity` and `--top-active <N>` multi-repo activity ordering and shallow-clone fallback.

## [3.2.11] - 2026-12-19

### Fixed

- The shared prerequisites checker no longer lets a check install Python by default. It sets `PYTHON_MANAGER_AUTOMATIC_INSTALL=false` for every tool it probes, so on Windows the Python install manager does not download a runtime when a check starts `python3`. A settings file or policy that turns automatic install on still applies.

## [3.2.10] - 2026-12-16

### Fixed

- The Windows install hint for Python names `Python.PythonInstallManager`, which provides the `python3` command, in place of the outdated `Python.Python.3.12`, which does not.

## [3.2.9] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 1 eval case that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

## [3.2.8] - 2026-12-08

### Fixed

- Docs and skills no longer contradict how the plugin behaves: the report schema names both readers of saved reports and the audit-suppressions exception, the principles pages note the opt-in `size --check` exit-code gate and that Go cover profiles carry no function regions, and audit-duplication hands you the jscpd install command to run yourself instead of running it.

## [3.2.7] - 2026-12-06

### Changed

- Shared `yaml_subset.py` now syncs from repo-root canonical `lib/yaml_subset.py`; no behavioral change to this plugin.

## [3.2.6] - 2026-12-04

### Changed

- Drop "in this version" from the skill bodies that state Bash has no CRAP and that no `check` gate exists, since the phrase compares against a version the reader never sees.

## [3.2.5] - 2026-12-03

### Changed

- `reference/target-scope.md` states the no-target default directly: a bare run, or a run given one path, covers that path, else the skill's default, which for most skills is this checkout.

## [3.2.4] - 2026-12-02

### Changed

- The several-repositories reference stops counting the plugin's skills.
- `/code-metrics:audit-duplication`, `/code-metrics:audit-coverage`, `/code-metrics:setup`, the type-debt action and the principles measures reference name each key and cite `reference/config.md` for its default instead of restating it; the CI check that pinned the restated defaults is retired.

## [3.2.3] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

## [3.2.2] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [3.2.1] - 2026-11-29

### Fixed

- `audit-size.sh` given paths that all lie in one git repository other than the working directory's measures that repository, as `--repo` would: the report is anchored at its root and reads its configuration. Before, it anchored at the working directory's repository and read that repository's references. The change scope and `--check` from outside the tree being measured still need `--repo`, and the usage text now says so.

## [3.2.0] - 2026-11-28

### Changed

- `audit-suppressions`: a directive with no reason on its own line now takes the comment lines directly above it as its reason. This covers comment directives, C# `#pragma warning disable` and C# and Java suppression attributes. For example, `# jq filters are literal text.` on the line above `# shellcheck disable=SC2016` now justifies it, and so does `// The raw list comes from a legacy API.` above `@SuppressWarnings("unchecked")`. A blank line, a code line, another directive or a shebang between the two still leaves the directive unjustified. A C# or Java documentation comment (`///`, or a `/** ... */` block) is never a reason, so a documented member's undocumented suppression stays unjustified. In other languages a documentation comment above a directive is read like any other comment.
- `audit-suppressions`: whole-tree scans run faster. The scanner skips files that contain none of their kind's directive literals, reads only a binary probe of files whose name gives no kind, and splits large scans across worker processes. Record order and content stay the same.

## [3.1.0] - 2026-11-28

### Added

- Add `--repo <dir>` to `dispatch.sh` and all five `code-metrics` audit entry scripts so scans can be anchored cleanly from outside the target repository.

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

### Fixed

- Batch exclude-glob evaluation in `pathglob.py --exclude-from`, add a `--git-tracked` fast path in `scope-filter.py`, and replace the pure-Bash loops in `detect-languages.sh` and `dispatch.sh` (`rebase_onto_cwd`) to cut scope/dispatch overhead.
- Invoke `lizard` with `-t <workers>` and sort rows deterministically in `lizard.py`.
- Handle `Source file found twice under different module names` in `mypy-report.py` so conflicting files are held out as `partial` instead of failing the whole `--all` run with `status: empty`.
- Short-circuit `audit-coverage.sh` when zero coverage artifacts exist, skipping `audit-complexity.sh` and coalescing well-known artifact discovery into one `find` call.

## [3.0.2] - 2026-11-28

### Fixed

- Shared `prerequisites.mjs` synced where this plugin carries it: on Windows, a `system-lib` probe and a `python-pkg` import check now run the PATHEXT launcher (for example `firecrawl.cmd`) instead of the extensionless shell shim beside it, which reported an authenticated `firecrawl` as missing. No other change to this plugin.

## [3.0.1] - 2026-11-28

### Changed

- Backfilled invocation probe file (`probes/audit.json`) and trimmed skill frontmatter descriptions (`audit`: 847 -> 339 chars, `audit-coverage`: 474 -> 330 chars, `audit-duplication`: 434 -> 302 chars, `audit-suppressions`: 898 -> 419 chars, `principles`: 415 -> 307 chars, `setup`: 944 -> 147 chars; total 4,012 -> 1,844 chars, saving 2,168 chars) while preserving all modes, directive families, `Not for` sibling exclusions, report-only/no-gate posture, and zero probe TR or FP regressions across all 4 probed skills.

## [3.0.0] - 2026-11-28

### Removed

- **Dropped legacy `~/.claude/code-metrics.yaml` and `.claude/code-metrics.local.yaml` dual-reads and `setup apply --copy-old`.** `resolve-config.py`, `setup-check.sh`, and `setup-apply.py` now read only the canonical config-cascade layers (`config_file` `userConfig` option via `--user-file`, `docs/conventions/code-metrics.yaml`, and `docs/conventions/code-metrics.local.yaml`).

## [2.0.5] - 2026-11-28

### Changed

- Align skill `## Next`, `## Related`, `## See also`, exclusion headings (`## What this skill does not do`), and description skill tokens with the successor-routing rule.

## [2.0.4] - 2026-11-27

### Changed

- `setup apply` walks the key reference `reference/config.md` for each key's default and provenance; the config template keeps only the defaults.

## [2.0.3] - 2026-11-26

### Fixed

- `audit` keeps the coverage table a table in its reply, and `size` offers the ratchet only when
  the user asks how to stop growth.

## [2.0.2] - 2026-11-26

### Fixed

- `audit` names what a shortened reply keeps word for word: the coverage table, each reference's
  provenance line with its section number, and that a measure with no reference has no standard.

## [2.0.1] - 2026-11-26

### Fixed

- `audit` and `audit-suppressions` present the printed report whole, with notes after it, so the
  coverage table and each reference's provenance reach the user; a frozen suppression count names
  the command that printed it; a long file that rarely changes gets no recommendation.

## [2.0.0] - 2026-11-26

### Changed

- **Code-metrics groups files by language, not by lane.** "Lane" now means only a worker that
  serves one pipeline stage. The `docs/conventions/code-metrics.yaml` key is `languages` (rename a
  `lanes:` key to `languages:`, with no alias), report rows carry `language`, the duplication
  summary is `by_language`, the type-debt total row is labeled `language-total`, `unavailable`
  lists `language/measure`, and `scripts/detect-lanes.sh` is `scripts/detect-languages.sh`. The
  dispatcher's `--disable-lane` and `--lane-globs` are `--disable-language` and
  `--language-globs`.
- **Breaking: reports use `code-metrics/v3`.** The renamed fields mint a new schema identifier, so a
  report or baseline written under `code-metrics/v2` is not compared with a new one; re-take it.

## [1.8.1] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [1.8.0] - 2026-11-24

### Added

- `/code-metrics:audit size --check` measures a generated copy at its canonical: the row carries
  the canonical's path and never fails on its own count, while the canonical keeps the rule. A
  file counts as such a copy only when a `scope.registries` cluster line
  (`<canonical> -> <member>...`) names it as a member and the new `size.copies_manifest` file
  lists the `<canonical> <copy>` pair. The key defaults to `null`, which exempts nothing.

## [1.7.4] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [1.7.3] - 2026-11-24

### Changed

- `/code-metrics:audit-coverage` and `/code-metrics:audit-duplication` gain a `## Related`
  section for links that apply only in some runs.

## [1.7.2] - 2026-11-23

### Changed

- Shared `html2md.py` and `suppression-scan.py` synced where this plugin carries them: comments removed, no behavior change.

## [1.7.1] - 2026-11-22

### Changed

- `reference/config.md` says a lane record absent from `docs/conventions/ecosystems/` is read from the legacy `.claude/ecosystems/`, and links the ecosystem-commands contract's "Legacy location" section.

## [1.7.0] - 2026-11-22

### Changed

- Lane records resolve from `docs/conventions/ecosystems/<lane>.yaml` (and `<lane>.local.yaml`), falling back to the legacy `.claude/ecosystems/` file of a name absent there; with both present the new file wins and one warning names both. `/code-metrics:setup check` reports records at either location and warns on a legacy file the new home shadows.

## [1.6.0] - 2026-11-22

### Added

- **A `config_file` userConfig option** names a YAML file holding your own settings for every repository, the `userConfig` layer under the team file and the personal override. The skills pass it to their scripts as `--user-file`.
- **`/code-metrics:setup apply --copy-old`** copies each old file's keys into its new location after a `--preview` and a yes, leaving the old files in place: the old user-global keys into the `config_file` option's file (while the option is unset it copies none and says to set it), the old personal keys into `docs/conventions/code-metrics.local.yaml`, warning when git does not ignore that file. `/code-metrics:setup check` names each old file and its new location.

### Changed

- **The personal override moves to `docs/conventions/code-metrics.local.yaml`** ([#18001](https://github.com/melodic-software/claude-code-plugins/issues/18001)), beside the team file, per the config-cascade layers. Recommended `.gitignore` line: `docs/conventions/**/*.local.*`.
- **Dual-read window for the old paths.** `~/.claude/code-metrics.yaml` is still read as the `userConfig` layer while the `config_file` option's file is absent, and `.claude/code-metrics.local.yaml` as the personal layer while the new file is absent. Each run prints one warning per old file naming its new location; with both files of a layer present the new one wins and the warning names both. A later release stops reading the old paths.

## [1.5.3] - 2026-11-21

### Changed

- Carries a generated copy of the config-cascade contract's config locations page at `reference/config-locations.md`, the one list of where plugin config lives.

## [1.5.2] - 2026-11-21

### Changed

- the shared prerequisites checker gains a latest-release mode

## [1.5.1] - 2026-11-19

### Changed

- **`reference/target-scope.md` regenerated.** The contract's adopters are now listed one file per
  adopting plugin in the repository's `docs/contracts/target-scope/adopters/`, and a new copy's
  `scripts/shared-copies.txt` line goes at its alphabetical place, so two adopter pull requests no
  longer edit the same lines. The target forms and every other section are unchanged.

## [1.5.0] - 2026-11-19

### Added

- **Several repositories in one run.** `/code-metrics:audit`, `audit-coverage`,
  `audit-duplication` and `audit-suppressions` take the target-scope forms (`--repo`,
  `--repos-from`, `--owner`, `--fleet`, `--skip`) and run once per repository from that
  repository's root, with one report section and one JSON document per repository. A repository
  other than the session's own is measured only when its checkout is clean at `origin/HEAD`, and
  then over its whole tree unless paths are named. Kept reports and `--findings` files stay with
  each repository. With no target form, nothing changes. The plugin now ships the target-scope
  contract as `reference/target-scope.md` and its own differences in
  `reference/several-repositories.md`.

## [1.4.1] - 2026-11-19

### Fixed

- `audit-size.sh --help` lists `--check`, says what each `size.check` rule fails, and gives the
  exit codes under `--check`. The help text now lives in the script as a string rather than its
  header comment.

## [1.4.0] - 2026-11-18

### Added

- **`/code-metrics:audit size --check` and the `size.check` key.** An opt-in check mode for a
  pre-commit hook or CI step the repository wires itself. `size.check` defaults to `report`, which
  fails nothing; `crossing` fails a changed file whose non-blank lines went from below
  `size.file_lines` at the base to at or above it; `crossing-or-growth` also fails a file already
  over the reference that grew. Exit 1 when a file fails, 2 when the check cannot decide. The
  failure text says to split the file along a real responsibility boundary, never to delete code
  or squash lines, and otherwise to raise the reference or exclude the file with a reason.

## [1.3.7] - 2026-11-18

### Changed

- `principles` now states its own rule for `shellmetrics` figures, comparing them only between
  runs on one machine, and points at the shellmetrics README instead of restating it.

## [1.3.6] - 2026-11-18

### Changed

- `audit-suppressions`: the skill body's correctness-rules section names no example rule ids and no longer shows a YAML block that sets them; the key, its empty default and where to set it are unchanged ([#16773](https://github.com/melodic-software/claude-code-plugins/issues/16773)).
- `audit-coverage`: "Getting a first artifact" drops the per-lane producer command table and says the project's own test run writes the artifact. The no-artifact line the report ends with now points at the plugin README's table only ([#16773](https://github.com/melodic-software/claude-code-plugins/issues/16773)).
- `principles`: the thresholds table no longer names vendor rule defaults (ESLint, ReSharper, CA1502, NDepend, SonarSource S3776), and the literature notes no longer name single-language implementations (radon, gocognit, PMD). Each claim keeps its source ([#16773](https://github.com/melodic-software/claude-code-plugins/issues/16773)).

## [1.3.5] - 2026-11-18

### Changed

- `audit-duplication` and the `principles` references no longer restate upstream tool figures:
  the jscpd exit and default-floor clauses, the SonarSource `S3776` default, and the vendor
  cyclomatic defaults with their read date are gone. Every rule they backed still stands.

## [1.3.4] - 2026-11-17

### Changed

- The bundled prerequisites checker's `when` also counts a config git tracks anywhere in the project directory's repository, from one `git ls-files` per run, so a repository whose only config sits in a subdirectory gets its probe line. A `config_any` item may now be a path from the repository root with `*`, `?` and `**` wildcards; `..`, `.` and absolute paths are rejected. When git is missing, fails or runs past two seconds, the entry counts as needed.

## [1.3.3] - 2026-11-17

### Changed

- The bundled prerequisites checker honors an entry's optional `when` (`config_any`: file names, or a file and a pattern its text must match): the SessionStart probe stays silent about the entry unless one of those configs sits in the project directory or above it, and `check` reports it INFO there.

## [1.3.2] - 2026-11-16

### Changed

- The bundled prerequisites stubs' node notice names the plugin whose hook printed it, and names a check skill of another plugin with the condition that that plugin is enabled.

## [1.3.1] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

## [1.3.0] - 2026-11-15

### Added

- **`/code-metrics:audit size --file-lines <n>`.** Replaces the `size.file_lines` reference for
  one run and writes no layer; the report names the option as the layer that supplied the number.
- **`/code-metrics:audit size --commits-since <date>`.** Adds, for each file at or above the
  reference, the commits since that date that touched it, authors containing `[bot]` left out,
  most-changed first: a table in the markdown report and a `file_commits` object in the JSON. It
  ranks and sets no cutoff.
- **`/code-metrics:audit size`, which reference.** With no code-metrics layer setting
  `size.file_lines`, the action looks for a file-length limit the repository's own linter or
  analyzer configuration already sets and counts against it. The plugin ships no list of tools or
  rule names.
- **`/code-metrics:audit size`, acting on a long file.** One reference and no second stage. A file
  over the reference is acted on only when it also changes often, by filing a tracker item, never
  by a refactor inside an unrelated change; `/toolchain:ratchet` is offered to stop growth.

### Changed

- The `scc` collector row is verified against `scc` 4.1.0 as well as 3.7.0, and the install hint
  names the v4 module.

## [1.2.4] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [1.2.3] - 2026-11-15

### Fixed

- `/code-metrics:setup check` reported every parsed ecosystem file
  (`.claude/ecosystems/<lane>.yaml`) as honored for lane detection, but the resolver ignores a
  file whose lane no layer lists under `lanes`. Such a file is now a WARN row that names the
  missing `lanes.<lane>` entry. A file for a listed lane keeps its PASS row. A file whose name
  is not a lowercase kebab-case lane id is a WARN row asking for a rename.

## [1.2.2] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [1.2.1] - 2026-11-15

### Changed

- The report schema and audit skill state the schema-identifier and producer-id rules as they are,
  without migration history, and the thresholds reference dates the vendor rule defaults with a
  recheck instruction.

## [1.2.0] - 2026-11-15

### Added

- A consumer can add a lane the plugin does not ship. List its id under `lanes` in the code-metrics
  configuration and give it a `.claude/ecosystems/<id>.yaml` record with `globs`. Each measure on
  that lane reads `unavailable` with the reason `no shipped collector for the <id> lane`. Its files
  still get a `file_lines` count through the `other` lane's collectors. A record whose id is not
  listed creates no lane, so lint-only records such as `markdown` or `yaml` change nothing. The
  schema accepts any lowercase kebab-case lane id, and the resolver drops any other id with a
  warning.

## [1.1.0] - 2026-11-14

### Added

- `/code-metrics:audit-suppressions` names each text file in scope whose language the scanner has
  no kind for: a `Not read` line in the report, an `unread` list in the JSON document, and a
  `Not examined` count in a `--findings` file. A binary file stays quiet.
- The scanner takes `--unread-to <file>` to write those paths; its stdout, `--count` included, is
  unchanged.

## [1.0.17] - 2026-11-13

### Changed

- The vendored prerequisites checker's usage and schema errors give `EXAMPLE_ENABLED` as the sample option name, one that names no plugin.

## [1.0.16] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.0.15] - 2026-11-12

### Changed

- Internal restructuring, no behavior change.

## [1.0.14] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [1.0.13] - 2026-11-12

### Changed

- Synced the shared library copies this plugin carries; their pointer records no longer carry an as-of date or recheck trigger.

## [1.0.12] - 2026-11-11

### Changed

- Internal simplification, no behavior change.

## [1.0.11] - 2026-11-11

### Changed

- `audit-coverage` and the `principles` reference files cite the "Coverage artifacts" rows of
  `reference/collectors.md` for lcov and coverage.py versions instead of restating them, and
  `principles` points at the shellmetrics README for shell-dependent values.
- `principles` now says the plugin has the `audit` skill and its `audit-*` siblings, names
  `audit-suppressions --findings` as the one findings file, and describes the mypy figure as a
  ratio over expressions. The c8 link in `audit-suppressions` points at the README section that
  exists. No behavior change.

## [1.0.10] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.9] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

- Internal simplification, no behavior change.

## [1.0.8] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.7] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.6] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.5] - 2026-11-10

### Changed

- Internal simplification, no behavior change.

## [1.0.4] - 2026-11-10

### Changed

- Shared `suppression-scan.py` synced where this plugin carries it: the scanner's code is simplified, and its output, exit codes and flags are unchanged.

## [1.0.3] - 2026-11-09

### Changed

- Simplified the shared setup-apply.mjs, spawn_noise.py and state-key.sh library copies; behavior is unchanged.

## [1.0.2] - 2026-11-04

### Changed

- Prose uses the vocabulary the planning chain settled on (scope, fallback chain, personal override, the Brief), and names the file or setting it means.

## [1.0.1] - 2026-11-04

### Changed

- The plugin now calls the config cascade's personal layer the personal override (the overlay name is retired); the setup check row reads "the personal override is gitignored" (#13191).

## [1.0.0] - 2026-11-03

### Added

- `/code-metrics:audit` is a router skill with three actions: `size` (lines per file),
  `complexity` (per-function cyclomatic, cognitive and Halstead complexity) and `type-debt`
  (typed-code percentage). Each action runs the same entry script as before, so the options,
  report and exit codes are unchanged.

### Removed

- The `audit-size`, `audit-complexity` and `audit-type-debt` skills are gone. Run
  `/code-metrics:audit size`, `/code-metrics:audit complexity` or `/code-metrics:audit type-debt`
  instead. The report `skill` field and the `dispatch.sh` id keep their old values, so reports
  taken before and after still compare.

## [0.9.0] - 2026-11-03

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

## [0.8.3] - 2026-11-03

### Changed

- The `principles` skill no longer names OMG's current ASCQM release; it points at the ASCQM formal versions list instead.

## [0.8.2] - 2026-11-02

### Changed

- Hook notices name the bundled checker command; `check` is optional (#12485).

## [0.8.1] - 2026-11-02

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#6633): a manifest may declare an optional `session_probe`, which opts the plugin into harness-ops' session-start probe.

## [0.8.0] - 2026-11-02

### Removed

- **The team layer is read only from `docs/conventions/code-metrics.yaml`** ([#12290](https://github.com/melodic-software/claude-code-plugins/issues/12290)). The older `.claude/code-metrics.yaml`, read in its place since 0.6.0 while the docs file was absent, is no longer read. While it exists, `/code-metrics:setup check` shows a WARN row naming it. `/code-metrics:setup apply` still carries its declared keys into the docs file when that file does not exist yet; then delete the old file.

## [0.7.9] - 2026-11-01

### Changed

- The audit and principles skill bodies drop flavor and repeated clauses; every rule, default, example and gate is unchanged.

## [0.7.8] - 2026-10-31

### Changed

- `/code-metrics:audit-suppressions` names `/toolchain:ratchet`, the ratchet's new name, as the skill that holds a suppression count in CI.

## [0.7.7] - 2026-10-30

### Changed

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

- Shared copies synced: links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.7.6] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.7.5] - 2026-10-29

### Fixed

- **`audit-coverage` and the per-project state key no longer pipe into an early-exit grep** ([#11034](https://github.com/melodic-software/claude-code-plugins/issues/11034)). `audit-coverage.sh` detects the artifact format by reading `head` through process substitution, and `lib/state-key.sh` checks the remote identity with a here-string, so under `set -o pipefail` a match can no longer read as a miss when grep exits before the producer finishes writing.

## [0.7.4] - 2026-10-27

### Security

- Shared `prerequisites.mjs` synced: each dependency probe runs from the library's own directory, so a probed tool never starts with the user's repository as its working directory.

## [0.7.3] - 2026-10-25

### Changed

- Shared `prerequisites.mjs` synced where this plugin carries it (#9684): `detect.version` accepts an exclusive `below` bound; no other change to this plugin.

## [0.7.2] - 2026-10-22

### Fixed

- The `audit-suppressions` pointers use the live ESLint `disable-rules` fragment and the Pyright `comments.md` source page, which resolve in the online link check.

## [0.7.1] - 2026-10-20

### Fixed

- The YAML subset reader no longer ends a double-quoted string at a backslash-escaped quote: `x: ["a\",b", c]` now reads as two items, `a",b` and `c`, as the shared `lib/yaml-subset.mjs` reads it, and a `#` comment after such a string is found correctly. The reader stays its own implementation because the plugin requires Python and treats Node as optional.

## [0.7.0] - 2026-10-20

### Fixed

- `/code-metrics:audit-suppressions`: the frozen count can now match the report. The bundled `suppression-scan.py` takes `--exclude <glob>` (repeatable) and `--exclude-from <file>`, so a caller passes the resolved paths and its `scope.exclude` globs and `--count` skips the same files the report does. Without them the output is unchanged. The skill's "Freezing the count" section shows how, and a test drives the audit over a fixture with suppressions in `scope.exclude` paths and checks `--count` given those globs returns the report's counts.

## [0.6.3] - 2026-10-20

### Fixed

- The jscpd adapter now leaves out a scoped file whose name is not valid UTF-8 and names it, with the bad bytes escaped, in the run's partial-reason line. jscpd 5.x failed the whole run with no report on such a name, and 4.x dropped the file without a message.

- Shared `prerequisites.mjs` synced: a `node-pkg` or `python-pkg` entry reads `CLAUDE_PLUGIN_DATA` only when its last path segment is this plugin's name or starts with `<plugin>-`, and treats a literal `${...}` value as unset, so another plugin's data directory reports `unverified` instead of `missing`.

## [0.6.2] - 2026-10-18

### Fixed

- The YAML subset reader no longer lets a quote inside a plain value hide a trailing comment: `title: it's fine # comment` now reads as `it's fine`. A quote opens a quoted string only where a value starts.
- A duplicate key inside a sequence-item mapping is now reported on the duplicate key's own line instead of the dash line.

## [0.6.1] - 2026-10-16

### Changed

- Shared `prerequisites.mjs` synced: the SessionStart probe now also reports a drifted git-hook entry for a plugin that ships `git-hooks/entries.json`. This plugin ships none, so its behavior is unchanged.

## [0.6.0] - 2026-10-13

### Added

- **Clone trend in `audit-duplication`.** A run compares its clone-class count with the newest earlier kept report of the same project and scope mode that measured something. The document gains `trend` (`clone_groups`, `previous_clone_groups`, `delta`, `previous_generated_at`, `previous_document`, plus `new_classes` and `grown_classes`, each class named by its first instance with its copy count) and the markdown ends with a `Clone trend:` line; the first run in a project prints neither. Earlier reports are read as untrusted input: only a regular file of at most 5 MB with the same `schema`, a one-line timestamp and integer counts from 0 to 10^9 qualifies, and anything else is passed over for the next older report. A class's copy count stays its number of instances. New `--keep` flag: a `--json` run also keeps its document as the next run's baseline.
- **`/code-metrics:audit-suppressions`.** Lists every lint and type-checker suppression in the lines the change's commits add (the default), the named paths, or the tree (`--all`), with its tool, rule ids and reason, and whether it is justified: a reason on the line, plus a rule id where the tool's syntax can name one (TypeScript directives cannot, so a reason alone justifies them). Covers ESLint, TypeScript, `noqa`, mypy, pylint, Pyright, Ruff, ShellCheck, C# `#pragma warning` and `SuppressMessage`, golangci-lint `nolint`, PowerShell `SuppressMessageAttribute`, markdownlint, RuboCop and Java `@SuppressWarnings`; a marker in a string, a Markdown code span or a fenced block is not counted. The new key `suppressions.correctness_rules` (default `[]`) lists rule ids whose suppressions are marked and counted; a list item that is not a string is dropped by name like any other wrong shape. The scanner is one shared file, `lib/suppression-scan.py`, copied into the skill; its `--count` prints `suppressions=<n>` and `unjustified=<n>`. Reports only, never gates. The plugin gains a plugin-level eval suite with four cases.
- **`/code-metrics:audit-suppressions --findings`.** Writes the report plus one review-findings file into the branch's findings directory (`.work/reviews/<branch-slug>/`, or the memory root `--memory-dir` names) for `/review:fanout fix`, without asking anything. Each unjustified suppression is a row under `code-metrics/audit-suppressions/rule-no-reason` or `code-metrics/audit-suppressions/rule-no-rule-id` (IMPORTANT, `Confidence` high, not auto-applicable), with a repo-relative `Location`, an `Action` naming where that tool keeps its reason, and `## Surfaces` counting each rule's declined candidates. A justified suppression is no row. With no current branch it writes nothing and exits 2. Bare invocation and `--json` are unchanged.
- **`schemas/code-metrics.schema.json`.** A JSON Schema for every configuration key, so a repository's CI can check its team file.

### Changed

- **Shared `prerequisites.mjs` synced: its per-probe timeout is now 20 seconds, up from 5.** A version or `system-lib` probe that resolves a secret or calls a network API, such as `firecrawl --status` behind a key-injecting wrapper, no longer false-fails on a slow run. A fast probe is unaffected; a hung one now costs at most 20 seconds per entry. No change to this plugin's own entries.

- **The team layer is `docs/conventions/code-metrics.yaml`.** The resolver reads it first; `.claude/code-metrics.yaml` is read only while that file is absent, and with both present the docs file is the whole team layer and one warning says the older file is ignored and can be deleted once no older release reads it. `/code-metrics:setup apply` writes the docs file and, on its first write, carries every declared key of an existing `.claude/code-metrics.yaml`, so resolved values do not change, and drops and names any key the contract does not declare; `apply` with no key does that move alone. It refuses, with exit 1 and nothing written, a symlinked, hard-linked or non-regular target or older file, a symlinked `docs/`, `docs/conventions/` or `.claude/`, and any of them resolving outside the repository, and it writes through an exclusive no-follow temp file renamed over the target. `setup check` warns while only the older file exists.
- **An invalid configuration value no longer stops an audit.** A layer outside the YAML subset is named with its line and read as absent. A value of the wrong shape (a quoted reference, a scalar where a list or mapping belongs, a control character, an exclude glob the matcher cannot compile) is named with its file, key and value and dropped; the key resolves from a valid higher layer, else the bundled default, never from a lower layer. These cases used to exit 2.

- **Plugin-variable behavior is read from the plugins reference.** `principles` keeps its `<plugin-root>` placeholder rule and points at where each plugin variable resolves instead of restating it, and the report-directory comment in `persist-report.sh` points at that one record.

### Fixed

- **`audit-suppressions.sh` names a configuration it cannot read** in one line and exits 2, where a failed read surfaced as a traceback and a later, unrelated error about the merge-base or the dispatcher.
- **`/code-metrics:audit-suppressions` says the frozen `--count` reads no configuration**: it counts files under `scope.exclude` and lane opt-outs that `--all` leaves out, so it can be higher.
- **`audit-suppressions.sh --help` prints the whole header**, ending on the sentence that gives exit 0 and exit 2 and their meaning, which it used to cut off.
- **Inline Python runs isolated.** Every `python -c` the entry points, the interpreter probe and `setup check` run now passes `-I`, so a `json.py` or other module a repository plants in the working directory is never imported in place of the standard library. Scripts run by path are unchanged: their sibling imports still resolve from their own directory.

- Shared library comments that restated Claude Code hook, plugin and managed-settings behavior now point at the live docs sections, and the prerequisites probe no longer gives a wrong reason for always exiting 0.

- audit-duplication: the jscpd adapter no longer puts the lane's file list on jscpd's command line. It writes the files to the `path` array of a temporary config file and passes `--config`, so the command line stays the same length for any lane and a large Bash lane on Windows reports its clone classes instead of failing with exit 3 and empty stderr. The lane is still one jscpd run, so clones across distant files are still found. When jscpd writes no report, the exit-3 message now names jscpd's exit code. Passing `--config` stops jscpd's own `.jscpd.json` discovery, so a consumer `.jscpd.json` no longer reaches the scan. jscpd 5.x also ignores a `package.json` `jscpd` key; 4.x still applies the keys code-metrics does not set.

- **Native Windows Python no longer makes audits measure nothing ([#6794](https://github.com/melodic-software/claude-code-plugins/issues/6794)).** Its CRLF stdout left a trailing carriage return on every path, glob, exclusion and registry value the dispatcher read back, so files fell into the `other` lane and the run exited 0 having measured nothing, or a configured registry was reported missing. The Python resolver now detects a CRLF interpreter and strips the carriage return before bash reads a line.

- **The shared prerequisites checker now finds a `python-pkg` in the plugin's own installed Python
  set.** A module that the interpreter cannot import on its own is looked up in the set a plugin
  with a committed `requirements.txt` installs into its data directory
  (`<data>/python/<lock hash>-<interpreter tag>/`), imported the way that plugin's launcher runs
  it. Before, such a package was reported missing. When the data directory is unknown (no
  `--data-dir`, no `CLAUDE_PLUGIN_DATA`), the entry reports `unverified` instead of failing.
  Refs #6112.

## [0.5.10] - 2026-10-07

### Changed

- **Upstream records ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Verification records carry recheck triggers specific to each claim, and citations of retired code.claude.com pages or drifted claims point at the live sections.

## [0.5.9] - 2026-10-07

### Changed

- **Test suite only; nothing shipped changes.** The replica-collapse test removes its temp dir with `addCleanup` right after creating it.

## [0.5.8] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.5.7] - 2026-10-07

### Changed

- **Test helper only; nothing shipped changes.** `tool-free-path.sh` forces native symlinks, so under Git Bash a link fails instead of copying a PATH directory into the temp dir.

## [0.5.6] - 2026-10-04

### Changed

- **Shared `prerequisites` checker copies synced ([#6225](https://github.com/melodic-software/claude-code-plugins/issues/6225)); no change to this plugin's behavior.**

## [0.5.5] - 2026-10-03

### Changed

- **Shared `prerequisites.mjs` synced ([#6084](https://github.com/melodic-software/claude-code-plugins/issues/6084)); no change to this plugin's lib.**
  The prerequisite check now counts a Windows App Execution Alias (a Store or winget install on PATH) as found,
  except App Installer's Python install stub. A `cli` or `runtime` entry can set `reject_store_alias` to skip aliases instead; no entry in this plugin does.

## [0.5.4] - 2026-10-03

### Changed

- `scripts/dispatch.test.sh`, `scripts/tool-free-path.test.sh`, `skills/audit-complexity/scripts/audit-complexity.test.sh`, `skills/audit-coverage/scripts/audit-coverage.test.sh`, `skills/audit-duplication/scripts/audit-duplication.test.sh`, `skills/audit-size/scripts/audit-size.test.sh`, `skills/audit-type-debt/scripts/audit-type-debt.test.sh`, and `skills/setup/scripts/setup-check.test.sh` declare the files they read without naming them in `# test-scope:` headers, so CI's test selection runs them when one of those files changes. Nothing the plugin runs changed.

## [0.5.3] - 2026-10-03

### Fixed

- The audits keep their report documents in code-metrics' own data directory, whatever
  `CLAUDE_PLUGIN_DATA` the Bash tool's shell holds. Another plugin's SessionStart hook can export
  its own data directory under that name for every Bash call, and the audits then wrote
  `reports/` there and pruned `<skill>-*.json` files in it down to the newest 20. An inherited
  value is now used only when it names code-metrics; otherwise the documents go to
  `~/.claude/plugins/data/code-metrics/reports/`, where Bash-run audits kept them before.

## [0.5.2] - 2026-10-03

### Changed

- Shared `prerequisites.sh`, `prerequisites.ps1` synced ([#5843](https://github.com/melodic-software/claude-code-plugins/issues/5843)); no change to this plugin's own behavior.

## [0.5.1] - 2026-10-02

### Changed

- **Shared `state-key.sh` synced ([#5837](https://github.com/melodic-software/claude-code-plugins/issues/5837)); no change to this plugin's lib.**
  It is now generated from the repository's canonical source by `scripts/sync-shared-copies.sh` and opens with a header saying so; edit
  the canonical, not the copy.

## [0.5.0] - 2026-10-02

### Added

- `prerequisites.json`, declaring the external tools this plugin runs and what stops working
  without each, and the generated `lib/prerequisites.mjs` checker with its `.sh` and `.ps1`
  stubs that read it ([#5841](https://github.com/melodic-software/claude-code-plugins/issues/5841)).

## [0.4.9] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.
- The plugin description is 500 characters or fewer, the limit claude.ai's marketplace sync enforces.

## [0.4.8] - 2026-10-02

### Fixed

- The `setup` `argument-hint` uses Claude Code's official bracket notation: it leads with its check
  action and keeps alternatives inside brackets with an unspaced `|`.

## [0.4.7] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.4.6] - 2026-09-30

### Fixed

- **`principles` spokes no longer point at the collector ladder and config reference through the literal plugin-root token.** The token is not substituted in a `reference/` file. The two reference docs are now relative links, the ladder file reads `<plugin-root>/scripts/collector-ladder.tsv`, and the skill gains a `## Spoke paths` section saying `<plugin-root>` is the plugin root directory.

## [0.4.5] - 2026-09-30

### Changed

- README: the pytest command passes `-o tmp_path_retention_policy=none` so test directories are not kept under `$TMPDIR`.

## [0.4.4] - 2026-09-30

### Fixed

- **`setup check` runs one measure per collector before reporting PASS.** A collector row passed on
  the adapter's version probe alone, so a tool that resolved on `PATH` but could not measure showed
  PASS. The row now runs one measure on a bundled fixture: PASS names the version and the measure,
  FAIL reports a tool that probed but did not measure, and WARN `probe only` marks a collector no
  bundled fixture can exercise.

## [0.4.3] - 2026-09-30

### Fixed

- **Reports are keyed per project and retention is scoped to the key.** `persist-report.sh` wrote
  `<data>/reports/<skill>-<stamp>.json` with no project key and kept the newest 20 per skill across
  every project on the machine, so a run in one repository could delete another's reports. Reports
  now land in `<data>/reports/<state-key>/`, the key comes from the synced `lib/state-key.sh`, and
  the newest-20 retention counts only that directory. Reports written before this change stay in
  place, unkeyed, and a run names them once on stderr. When no key can be derived the run keeps no
  report and says why.

## [0.4.2] - 2026-09-30

### Changed

- **The duplication size limits cite their upstream basis.** `reference/collectors.md` has a
  `Duplication size limits` table with a basis, verification date and recheck trigger for the jscpd
  `--max-size` default, the SonarJS file-size limit and the SonarQube duplication rules. `config.md`
  and the config template point at it instead of restating the figures. The jscpd row records that
  the documented "no limit" default contradicts the 1mb skip a live run shows.

## [0.4.1] - 2026-09-30

### Fixed

- **The setup check no longer lists `adapter_paths` as a collector.** `adapter_paths.py` is the
  shared helper the collector adapters import, not a collector, but the check's collector loop
  reported it as a passing row with no detail. The loop now skips it, and the setup-check test
  asserts the table has no `adapter_paths` row.

## [0.4.0] - 2026-09-29

### Changed

- **Breaking: reports use `code-metrics/v2` and root-relative paths.** The schema identifier is now
  `code-metrics/v2`. Every measured path is relative to the new `root` object (the repository root,
  or the working directory outside a work tree), and `scan_root` records where the scan started.
  v1 documents are not comparable path-for-path, so a baseline taken under v1 must be re-taken.
  Producers emit v2 only.

## [0.3.24] - 2026-09-29

### Fixed

- **The type-debt lane-total row is labeled `partial` when files are held out.** A Python lane row
  summed only the files mypy measured but carried no sign of it, so a reader of the row alone could
  take it for the whole scope. Its labels now read `lane-total, partial` (and `mypy-reported-errors`
  when mypy exited non-zero), matching the run row's `partial` status. `audit-type-debt` and
  `report-schema.md` state it.
- **The excluded-only file count in the duplication summary has one source.** `report.py` `render`
  kept its own copy of the calculation that `files_excluded_only` already does, and the copy skipped
  the guard against an instance with no `file`. It now calls the function. The rendered sentence is
  unchanged, and the `audit-duplication` summary-lines sentence is split in two.

## [0.3.23] - 2026-09-28

### Fixed

- **Three suites pass on a host with more tools than CI.** `audit-size`'s all-unavailable case runs on the tool-free PATH, so an installed `scc` cannot measure. `audit-duplication`'s live hook-utils case counts only clone groups that span two copies, since clones inside one copy are the library's own. `dispatch.test.sh` creates its fixture tag with `--no-sign`, so a global `tag.gpgsign=true` cannot abort it. Test-only.

## [0.3.22] - 2026-09-28

### Added

- **`summary.files_excluded_only` counts files that survive only as sanctioned
  exclusions.** `summary.files` still counts surviving clone rows. After
  a total exclusion those files are no longer invisible next to the scope's
  file count: resummarize and the markdown name them.
- **Skill-body default sentences are pinned to `config-defaults.json`.**
  `scripts/check-code-metrics-skill-prose.py` checks the duplication defaults (in
  `audit-duplication` and the `principles` measures reference), the four `coverage.*`
  defaults in `audit-coverage`, `type_debt.reference`, the cyclomatic reference, and the
  file-length reference. The README known-gap that left those sentences unbound
  is replaced by the gate.

## [0.3.21] - 2026-09-28

### Changed

- **Skill descriptions trimmed to 500 characters or fewer (#4661).** All six listed skills ran
  over 500, each between 954 and 1,001 characters. Each now leads with its use case, keeps its
  quoted trigger phrases, and names its nearest sibling. What the bodies already carry is cut:
  collector lists, reference citations, and output-shape detail. `check-listing-budget.sh
  plugins/code-metrics/skills` goes from 5,803 to 2,699 characters. `audit-size` still names
  `--all`, which its description test pins. No skill is renamed or merged.

## [0.3.20] - 2026-09-28

### Changed

- **Convention adopter rows land for the surfaces this plugin already implements**
  ([#3847](https://github.com/melodic-software/claude-code-plugins/issues/3847)).
  `docs/conventions/config-cascade` gains the `.claude/code-metrics.yaml` Implementers row (all
  three layers, per-key override). `docs/conventions/ecosystem-commands` gains a Consumers row:
  this plugin reads `globs` and `enabled` only, never a verb. The README known-gap that deferred
  those rows is gone. No resolver, key, or collector change.

## [0.3.19] - 2026-09-28

### Fixed

- **Two same-named Python modules under hyphenated directories no longer make the whole Python lane
  `unavailable`.** mypy's module walk stops at a directory whose name is not an identifier, so
  `a-dir/mod.py` and `b-dir/mod.py` both derive `mod`, and mypy used to stop before analysis with a
  duplicate-module error. The `mypy-report` collector now holds the later file of each such pair
  out before running mypy, measures every other file, and reports the run row as `partial` with
  each held-out file named in its reason. A duplicate that only mypy's `__init__.py` naming mode
  produces is held out from mypy's own message and the run repeats. Any other blocking mypy error
  still reads `unavailable` with mypy's message.

## [0.3.18] - 2026-09-27

### Fixed

- **A total sanctioned-replication exclusion no longer leaves two unexplained file counts.** When a
  registry excluded every clone group, the duplication report read `Files with clones: 0` beside a
  scope header counting every scanned file, with nothing saying why. The two measure different
  populations and stay apart: the exclusion line now adds how many files hold nothing but excluded
  groups, and that `Files with clones` counts surviving groups only. `reference/report-schema.md`
  states which population `summary.files` and `scope.files` each describe. A run with no exclusion,
  or whose excluded groups touch only files a surviving group also touches, renders as before.

## [0.3.17] - 2026-09-25

### Changed

- Comment-only pass with /code-tidying:dissolve-comments: restating comments, history narration and ticket back-references removed from scripts and tests, over-budget rationale shortened. Every edit is certified comment-only by a token-level proof, so behavior is unchanged; the removed text is recorded in the commit bodies.

## [0.3.16]

### Fixed

- `audit-duplication` refuses a non-integer `duplication.rollup_depth` (a float, a quoted integer, or other text) with a usage error that names the key and the value. It no longer falls back to 2 in silence.

## [0.3.15] - 2026-09-21

### Changed

- American spellings throughout this plugin's prose, ahead of the `en-us` locale the
  shared typos config adopts. Wording only: no behavior, option, default, or identifier
  changes. Released sections were corrected in place on the same terms.

## [0.3.14]

### Changed

- The fourteen collector suites build their tool stubs and run the adapter through one shared harness module under collectors/harness, and the four parser suites share a conftest for running and parsing. Collected case counts, stub bytes and the setup check output are unchanged.

## [0.3.13]

### Changed

- The five audit skill suites source one bundled test-helpers.sh for their pass, fail, assert and assert_doc helpers, the Python resolution and the tool-free-PATH assertion instead of five inline copies; audit-duplication and audit-size now assert JSON documents through the same assert_doc. Green-path output, case labels and exit codes are byte-identical; only red-path excerpts change shape.

## [0.3.12]

### Changed

- The fifteen collectors resolve paths, versions and verbs through adapter_paths and the four coverage parsers through a new parser_paths module instead of per-file copies; the redundant JSONDecodeError clauses are dropped. Envelopes, usage text and exit codes are byte-identical.

## [0.3.11]

### Changed

- The five audit entry scripts and the dispatch and lane-detection scripts print their usage banner, split the config option, resolve the config ladder and emit the rendered document through one entry-common library instead of seven copies. Help text, exit codes and reports are byte-identical.

## [0.3.10]

### Changed

- Share the capped stderr note and line counter in dispatch, the lane measure helpers in the report, the path normalizer in pathglob and the config error clauses in resolve-config (behavior unchanged).

## [0.3.9]

### Changed

- audit-coverage: join.py builds each function row's identity keys once, drops an unused unmatched list from the artifact merge and a self-assigning status branch; crap.py drops a dead rstrip; audit-coverage.sh probes the Go profile format with an if like its sibling probes. Output byte-identical on every fixture.

## [0.3.8]

### Changed

- audit-duplication: registry-filter.py finds a row's sanctioning registry through one helper and drops a one-line wrapper, and its shell and pytest suites share a JSON assertion helper and one subprocess runner. Output byte-identical.

## [0.3.7]

### Changed

- setup skill: setup-apply.py always writes the header plus body instead of rebuilding a header that the following override replaced anyway, and setup-check.sh probes the work tree and relative path once per layer before branching on tracked state. No behavior change.

## [0.3.6]

### Changed

- collectors: scc.py builds its rows through one helper, normalizes each filled path once and reads its chunk budget with an empty default; type-coverage.py spells its node-failure fallback explicitly and drops translate defaults no caller used; the scc, shellmetrics, sonarjs and type-coverage suites share their stub and project builders. Output byte-identical.

## [0.3.5]

### Changed

- skill entry scripts: audit-size.sh and audit-type-debt.sh extract --config by shifting the positional list instead of hand-indexing, audit-complexity.sh passes its measure list as a literal, and the size and type-debt suites drop a no-op PATH prefix and emit their mypy stubs through one helper. No behavior change.

## [0.3.4]

### Changed

- coverage parsers: lcov.py builds and folds function records in one loop and guards malformed DA lines like its sibling branches, coverage_py_json.py sorts its function list in place of a two-step sort, and go_cover.py inserts block records through setdefault. Output byte-identical on every fixture.

## [0.3.3]

### Changed

- collectors: jscpd.py drops a dead pre-initialization, an unused command default pair and an inert empty-string fallback, lizard.py looks up wanted paths once, dupl.py tests the probe result directly, gocognit.py's docstring matches its probe output, and the dupl and jscpd suites read one instance and one reason file once. No behavior change.

## [0.3.2]

### Fixed

- **`audit-coverage` names a failed cyclomatic collector on the crap row whatever the coverage
  row says, and the summary names the exit-3 cause.** The branch that reported a collector which
  did not resolve, or ran and produced nothing parseable, sat behind the coverage-status check,
  so any lane whose coverage was `partial` (the normal case, since test files and excluded
  sources rarely all appear in one artifact) reported the partial count on its `<lane>/crap` row
  instead, and the run exited 3 with an empty stderr, `Functions: 0`, and no visible reason. The
  crap row now reads `cyclomatic collector <name> <status>: <reason>` ahead of the coverage
  status, and the shared renderer adds an `Exit 3:` summary line naming every run row whose
  reason carries the dispatcher's `collect failed (exit 3)` prefix, in this skill and in
  `audit-complexity`.
- **The markdown table keeps the highest-CRAP functions under its 200-row cap.** The shared
  renderer sorted every row by file and line after the over-reference count, and the coverage
  skill's default reference is null, so a tree with more than 200 rows rendered its
  alphabetically-first files and dropped the rest, including the most complex untested
  functions, which is the one thing the CRAP column is for. Rows over a reference still come
  first; after them function rows sort by CRAP descending with a null CRAP last, file rows by
  coverage ascending with a null percentage last, and file and line only break ties. Rows without
  those values, every other skill's table, are ordered as before, by their primary value.
- **A run that finds no coverage artifact says how to get one.** The report listed the paths it
  searched and stopped, which told the reader what was missing and nothing about how to produce it,
  and the skill will not run a test or install a tool on its own. The skill body and the README now
  carry a "Getting a first artifact" table, one row per lane naming the producer, the command
  shape, the file it writes, with whether that file lands on an auto-discovered name, and the
  producer's documentation page the row was verified against, dated, under a stated recheck
  trigger; the markdown rendering of a no-artifact run ends with a line pointing at that table. The JSON
  document is unchanged and the script still runs nothing.
- **A partial coverage row says which scope files the artifacts left out.** The row reported
  `partial, N of M scope files present in the artifacts` and nothing else, so a reader could not
  tell whether the M minus N were test files no artifact records or source files the suites never
  reach. The coverage run row now carries an additive `missing` key in the JSON, every absent
  scope file root-relative and sorted, and its reason names the first five with a `+N more in the
  JSON` count; a row that found no artifact at all still names the paths searched instead.
- **The plugin's own suites can measure `join.py`.** `test_join.py` drives `join.py` in a child
  interpreter, which coverage.py leaves unmeasured unless told otherwise, so a coverage run over
  the plugin recorded the module at 17 percent by line and every function in it at 0 percent, and
  the coverage skill fed those numbers back as the highest-CRAP function in the tree while the
  suite demonstrably exercised it. A `.coveragerc` in the plugin directory now turns on
  coverage.py's `subprocess` patch (7.10 or later) and sets `source = .`, a test pins the setting
  so it cannot be dropped silently, and the README states the invocation; under it `join.py`
  reads above 90 percent by line and `join` itself above 95. What the coverage skill reads and
  reports is unchanged.

## [0.3.1]

### Added

- **`audit-duplication` merges detector pairs into clone classes.** `jscpd` and PMD CPD report a
  clone as a pair, so N copies of one fragment arrived as N-1 rows and the summary counted the
  fragment's lines N-1 times. A post-pass (`cluster-clones.py`) now joins rows that share an
  instance with an identical file and line range into one row per class, the instances sorted by
  path and the row labeled `clustered`; the lines count once. The merge joins on identity, not
  overlap: a copy that shares only part of a fragment stays its own group.
- **Explicit size and line caps, reported instead of hidden.** `duplication.max_size` (default
  `1mb`, binary units) and `duplication.max_lines` (default `null`) are applied by the jscpd
  adapter before the tool runs, because jscpd 4 and 5 disagree on their own `--max-size` and
  `--max-lines` defaults and on what `0` means, and neither names a skipped file. A skipped file
  makes the lane's run row `partial` with the count and the largest file, the document `partial`,
  and the markdown summary carries a `Partial:` line. `0` or `null` means no cap.
- **Registry cluster lines.** A sanctioned-replication registry line `<canonical> -> <member>...`
  names a root-relative canonical copy and the plugin paths or gitignore-style globs that carry
  it, so a canonical file outside any plugin (this repository's `lib/hook-utils.sh`) can declare
  its copies; instance paths are compared root-relative and the first matching line wins. A plain
  line is still one path-within-plugin taken whole.
- **Per-lane and per-directory rollups.** `summary.by_lane` and `summary.by_directory` (every
  ancestor of each class's first instance, cumulative) are additive `code-metrics/v1` fields,
  computed after registry exclusion; `duplication.rollup_depth` (default 2) decides how deep the
  markdown `## Rollup` section lists. A class is attributed by its first instance after a
  root-relative sort, so the rollup reads the same from the repository root and from a
  subdirectory. The schema reference states that readers ignore unknown keys.
- **Run rows carry the install hint as a field.** `run[].hint` holds the first install hint a
  failed probe produced, apart from the prose reason, so a renderer can print it once.

### Changed

- **The duplication markdown reads as a duplication report.** Clone rows are listed largest
  first; the summary line is `Files with clones: N.` instead of the size-shaped `Files. Functions.
  Over reference.`; an empty exclusion list is stated with its reason; and a run in which no clone
  detector resolved for any lane opens with one headline carrying the install hint and
  `/code-metrics:setup`. The skill offers that install to the user and never performs it
  unprompted. Every other skill's document renders as before.
- **`reference/collectors.md` pins jscpd 5.2.0** and records the 4.x maintenance line (4.3.0),
  which the adapter also translates, the binary size grammar, and the token-count difference
  between the majors.

### Fixed

- **A lane that skipped every file is `partial`, not `empty`**, and the zero floor counts a
  `partial` duplication row as measured, so an all-excluded or clone-free lane that skipped a file
  still states `duplicated_lines: 0`.
- **A run from a subdirectory matches the same registry lines as a run from the root**, because
  instance paths are normalized against the repository root before matching.

## [0.3.0]

### Added

- **`audit-type-debt` reports per file.** One row per scope file the tool listed (`function`
  null) plus one row per lane labeled `lane-total`; the summary's `Files:` count is the file
  rows, where it read 0 before. The Python lane row sums the file rows, so a change-scoped run
  reports the scope's own coverage rather than everything mypy followed. mypy names modules, not
  files, so the collector re-derives its `--explicit-package-bases` naming from each scope path
  (checked against a real 186-file run of this repository, every listed name matched), matches
  the shorter names a config base such as `mypy_path = src` gives by suffix, and, when nothing
  matches, keeps mypy's own Total as the lane row and says so in the run row's reason. A
  TypeScript file row carries `any_count` alone, the occurrences
  `type-coverage --detail --show-relative-path` lists for the file, because the CLI exposes no
  per-file denominator; the tsconfig program's file set is read through the project's own
  `typescript`, so a scope file the program leaves out gets no row and is counted in the run
  row's reason rather than reported as 0. In the raw rows the lane row comes first, and the
  rendered table leads with it and never drops it under the row cap.
- **mypy's error count reaches the run table.** When mypy exits 1 the Python run row's reason
  reads `mypy reported N errors (M missing stubs)`, the missing ones being the `import-untyped`
  and `import-not-found` codes; `--show-error-codes` and `--no-pretty` are passed so a consumer
  config that hides codes or wraps messages does not hide the count.

### Changed

- **An `ok` run row carries what its collector said on stderr.** The dispatcher dropped an
  adapter's stderr on exit 0; it is now the row's reason (500 characters, newlines folded), and
  null when the adapter said nothing. Every skill's run table gains this.
- **The renderer sorts a `file: null` row among file rows and joins rows per lane.** The
  `lane-total` row and a file row can tie on every earlier sort key, which compared `None` with a
  path; and two lanes' rows with the same values used to join into one line, because the join
  key left the lane out.

### Fixed

- **`audit-type-debt`: an aborted mypy run no longer reads as 100% typed.** mypy exits 2 on a
  blocking error (a duplicate module name, a usage or config error) before analyzing anything and
  still writes a report whose only row is `Total 0 0 100.00%`; the collector accepted that as a
  measurement labeled `mypy-reported-errors`, so a repository carrying sanctioned replication read
  as fully typed over zero expressions. Exit 2 is now the adapter contract's exit 4: the Python row
  reads `unavailable` with mypy's own message and the run continues. A Total row with zero
  expressions reports `type_coverage_pct: null`, never 100.
- **`audit-type-debt`: sanctioned replication measures instead of aborting.** The collector passes
  `--explicit-package-bases`, so mypy names each module by its path (`plugins.a.lib.x`) and two
  same-named files under identifier-named directories no longer collide. Same-named files under
  two hyphenated directories still collide, because mypy's module walk stops at a directory whose
  name is not a Python identifier; that case reaches the `unavailable` row above. mypy accepts the
  flag only with namespace packages on, so when the consumer's config turns them off the run
  repeats without it, in mypy's own `__init__.py` naming, and the run row's reason says so.
- **`audit-type-debt`: no `.mypy_cache/` in the consumer's tree.** The collector passes
  `--cache-dir` with the platform's null device, mypy's documented value for disabling the cache;
  a one-shot report gained nothing from it (6.8s without a cache against 8.2s with a warm one over
  this repository's 179 Python files).

## [0.2.3]

### Changed

- **`audit-type-debt`, `principles`: description prose no longer addresses the reader.** Anthropic's skill-authoring guidance keeps first and second person out of a description because it is injected into the system prompt; the rewritten clauses name the user, the session, or the repository instead. Quoted trigger phrases are unchanged.

## [0.2.2]

### Fixed

- **`principles`: the Halstead split-file answer overstated what the formula supports.** The
  quick guide said difficulty "should not have" moved when a file was split, and eval 1 expected
  the same. Difficulty `(n1/2) * (N2/n2)` carries no explicit length term, but both factors change
  per half on a split, and a radon run on two functions measured together and apart gave 1.667 for
  the whole against 1.000 and 1.800 for the halves. The entry and the eval now say per-file
  difficulty legitimately moves on a split, in either direction.
- **`principles`: the §8.2.115 reading is labeled as the plugin's.** thresholds.md, measures.md,
  and the configuration reference presented "a function's non-empty lines as a percentage of the
  file's" as the clause's words. The clause states `MaxNumberOfNonEmptyLinesOfCode` with a default
  of "5%" and names no base; the percentage-of-file base is this plugin's reading, and thresholds.md
  now carries the four-part verification record for it (OMG ASCQM v1.1 and the ISO edition, as of
  2026-09-11, recheck on a new revision). The same files now name ISO/IEC 5055:2021 as the ISO
  publication of ASCQM v1.0, with v1.1 identical for the cited clauses, and note that the
  document's informative CWE summary rows carry different defaults (1000 lines per file, 10%) from
  its detection patterns (5%, 90%).
- **`principles`: McCabe's framing and Campbell's switch rule are quoted as written.** McCabe 1976
  frames cyclomatic complexity for modules that are "testable and maintainable", not testability
  alone; Campbell v1.7 states "a switch and all its cases combined incurs a single structural
  increment". measures.md and literature.md carry both verbatim.

### Changed

- **`principles`: the quick guide answers "which measure should I look at" with an intent-keyed
  tree**, each branch grounded in its primary: testing burden to cyclomatic (McCabe; NIST SP 500-235
  sets the test count equal to it), readability to cognitive (Campbell), diff size and copying to
  lines per file and duplication (ISO/IEC 5055 CWE-1080 and CWE-1041), and whether a suite would
  catch a fault to the mutation-testing presence gate, because coverage records execution and the
  primary literature disagrees on how well it predicts fault detection (Inozemtseva and Holmes
  2014 against Gopinath, Jensen and Groce 2014 and Kochhar, Thung and Lo 2015). A duplication entry
  states that no reference ships and that the percentage moves with `duplication.min_tokens`, and
  the routing table names the plugin's report-schema reference for the report vocabulary.
- **`principles`: the no-verdict rule is stated once**, at the top of the skill body, and the
  reference files no longer cite the marketplace's ADR by number, which a consumer of the installed
  plugin cannot read.
- **`principles`: the reference files state present-tense facts and carry no research narrative.**
  The thresholds file's account of how ten candidate values were commissioned from a social post,
  scrutinized at an interview, and full-text searched is replaced by a table of popular numbers with
  no found source, naming what was checked and what was not; literature.md states each source's
  confidence and its basis without narrating the pass that established it. For the record, that
  candidate list was 22 (cyclomatic), 22 (cognitive), 80 (Halstead difficulty), 500 (lines per
  file), 100 (coverage), 25 (CRAP), and four zeros for count-based concerns; 20 and 1000 survived
  as shipped defaults because a citation exists for them, and the rest traced to no source.
- **`principles`: a `## Next` section** names the audit skill for the measure in question and
  `/code-metrics:setup` for setting the reader's own reference values, in the mention-only shape
  the sibling skills use.
- **`principles`: literature.md gains a coverage-and-test-effectiveness section** citing the five
  primaries above with their DOIs, and a duplication row in the thresholds table records that no
  duplication reference ships and why.

## [0.2.1]

### Changed

- **`audit-size` measures every text file in scope.** Files whose extension no language lane
  claims (markdown, JSON, YAML, PowerShell, a `Makefile`) used to count toward `scope.files` and
  then went unmeasured. They now land in a catch-all `other` lane that the ladder serves with
  `file_lines` alone: `scc` and the bundled counter count any text file, and every other measure
  carries a `not-applicable` row for the lane, so complexity, duplication, type-debt, and
  coverage runs settle exactly as before. `lanes.other.enabled: false` opts the lane out. A file
  the consumer's ecosystem globs leave out of its extension's lane is still dropped, not moved.
- **Lane detection and the run table stop forking per file and per field.** The extension lookup
  returned its lane through a command substitution, one fork per scoped file, and each run row
  was written with one interpreter call per field; the lookup now returns through a variable and
  a row is one call. A whole-tree `audit-size` run on this repository takes about two seconds.
- **A lane's file list reaches its collector through a file, not the argument vector.** The
  dispatcher passes `--paths-from <file>` to every adapter's `collect` verb, read through the new
  shared `scripts/collectors/adapter_paths.py` (positional paths still work and combine with it),
  because a whole repository's lane is thousands of paths and Git Bash under Windows caps a
  native process's command line far below that. The `scc` adapter feeds scc itself in chunks
  under an argument budget (`CODE_METRICS_ARGV_BUDGET` overrides it) for the same reason.
- **A file the scope filter cannot read is named on stderr.** It is still dropped, so one locked
  file does not turn its whole lane unavailable, but it no longer vanishes from the scope with
  nothing said.
- **A file `scc` says nothing about is still counted.** scc lists only the languages it knows,
  so a lockfile or an extensionless text file in the catch-all lane came back with no row and the
  lane still read as measured. The adapter now counts every requested file scc omitted, total and
  blank lines, and labels the row `comment-agnostic` with `lines_comment` and `lines_code` null.
- **The rows under the over-reference block are ordered by the number they report.** After the
  rows over a reference (furthest past it first), the rest sort by the primary reference's value,
  largest first (smallest first for a `below` reference such as coverage), so a size report reads
  longest to shortest instead of alphabetically, and the 200-row cap names the key it kept the
  top rows by. The `thresholds[]` entries now carry `value_key` and `direction` so a consumer of
  the JSON can tell which value a reference was applied to.
- **An empty change says how to widen the scope in the markdown headline too**, beside the run
  row's reason.
- **`Functions:` leaves the summary line when no function rows exist**, which is every
  `audit-size` report in `file-lines` mode.
- **One provenance sentence for the 1000-line reference.** The report, the `audit-size` body, and
  the principles threshold table carry the same words, sourced from `scripts/config-defaults.json`
  and checked by the `audit-size` suite. The `audit-size` description names `--all` as a
  first-class scope alongside the `change` default rather than disowning it.

## [0.2.0]

### Added

- **`scope.registries`**, the sanctioned-replication registry list every audit reads. The
  dispatcher collapses the per-file and per-function rows of every copy of a listed file into one
  row labeled `replicated` with a `replicas` object (`count`, `registry`, `line`, `path`,
  `files`), so a file vendored into ten plugins shows each function once and its over-reference
  count once, and `summary.files` still counts every copy. `duplication.registries` stays as the
  older name, read when the scope-level list is empty. New `scripts/replica-collapse.py` and
  `resolve-config.py --format registries`; `audit-duplication` reads its registries through the
  same format.
- **Default scope exclusions.** `scope.exclude` now defaults to `**/node_modules/**`,
  `**/vendor/**`, `**/dist/**`, and `**/build/**`, and the document carries
  `scope.exclusions[]` (one `{pattern, files}` per glob that matched) so the markdown can say
  which exclusion dropped what. Fixtures and evals stay in scope; a team file that sets the key
  replaces the list whole.
- **The persisted document.** Every markdown run writes the `code-metrics/v1` document it
  rendered to `CODE_METRICS_REPORT_DIR`, else `<CLAUDE_PLUGIN_DATA>/reports`, else
  `~/.claude/plugins/data/code-metrics/reports`, keeping the newest twenty per skill, and the
  table's cap line and the summary name that path. A directory that cannot be written is
  reported on stderr and the cap line says to re-run with `--json` instead. New
  `scripts/persist-report.sh`, sourced by all five entry points, and `report.py render
  --document`.
- **Progress on stderr** for a run whose scope passes two hundred files, or under
  `CODE_METRICS_PROGRESS=1`; `=0` silences it.

### Changed

- **The markdown table joins each function's rows.** One line per function carries every
  collector's values (a cyclomatic row and a Halstead row no longer print the same function twice
  with complementary nulls); a row with no start line joins the one function of its name in the
  file and stays separate when the name is ambiguous, and rows whose values disagree are never
  merged. The JSON keeps one row per collector. A Labels column now shows `start-line-only`,
  `file-level`, `multimetric-approximation`, and `replicated`. Rows over a reference sort by how
  far past it they sit, worst first, then by file. A Halstead value of 0 gets a footnote saying
  it is a measurement.
- **Collectors run in parallel**, one process per lane and measure, capped at the CPU count or
  `CODE_METRICS_JOBS`; the run table and the rows come out in lane order whatever the concurrency.
  The scope's normalization, deduplication, and binary sniff moved from a shell loop with two
  subprocesses per file into `scripts/scope-filter.py`, and `detect-lanes.sh` lower-cases
  extensions in the shell. A whole-tree run on this repository went from 95 seconds to 49, the
  remainder being shellmetrics' own time.
- **An empty change scope says why.** The `*/*` run row's reason names the merge-base ref and
  the `--all` alternative when the branch sits at it with a clean tree, or says the changed files
  belong to no lane.
- **ESLint with no configuration is `unavailable`, not a failed run.** The adapter contract
  gains exit 4, "resolved but cannot run here": `eslint-complexity` returns it when ESLint
  reports that it found no configuration for the files, and the dispatcher writes an
  `unavailable` row carrying ESLint's own message instead of failing the run with exit 3. The
  adapter does not look for a configuration file itself; ESLint resolves it per target file.
- **Version probes for tools with no version flag.** `multimetric` reports the distribution
  version from the interpreter its launcher names, `gocognit` the module version from `go
  version -m`, and both read `version unavailable (<tool> has no version flag)` rather than
  `unknown-version` when nothing answers.

## [0.1.9]

### Fixed

- **The tool-free PATH in the audit suites is derived from the collector ladder.** Each suite
  that builds an environment with collectors removed used to keep a second, hardcoded list of
  tool names off PATH. A collector added to `scripts/collector-ladder.tsv` stayed reachable
  and the no-collector case stopped being tool-free. The excluded set is now the ladder's tool
  column (skipping the reserved `none`, `n/a`, and `deferred` rungs) plus the PATH binaries those
  adapters look up, and after that environment is built the suite asserts that none of those
  collectors still resolves. Python interpreters on that PATH are resolved to a non-mutating
  executable so a pyenv (or similar) shim cannot prepend skipped collectors back onto PATH.

## [0.1.8]

### Added

- **`audit-complexity`, `audit-coverage`, `audit-duplication`, `audit-size`, `audit-type-debt`,
  `setup`**: a `## Next` section naming the skill that normally runs after this one, in the
  mention-only shape the skill-body rule describes.

## [0.1.7]

### Changed

- **The configuration reference's key table can no longer disagree with the bundled defaults.**
  `reference/config.md` restated every key from `scripts/config-defaults.json` as hand-maintained
  prose, and nothing checked the two against each other, so a key added, removed, or given a
  different default left a stale reference that reads exactly like a current one. A repository gate
  (`scripts/check-code-metrics-config-reference.py`, run on every change) now pins the table's key
  column and default column to that file: every non-reserved defaults leaf must be documented by
  exactly one row, every row must document a key that exists (or be marked `absent`), and each
  row's default must equal the canonical rendering of the value, pipes escaped and backtick fences
  widened so a value carrying markdown-significant characters cannot produce a broken table that
  still passes. The third column stays hand written; the document's prose is unchanged apart from
  a paragraph saying what the gate covers. The prose copies of default values in the skill bodies
  remain unbound and are now recorded in the README's known gaps.

## [0.1.6]

### Fixed

- **A Cobertura class is no longer keyed under the wrong source root.** A multi-root build declares
  several `<source>` roots and each class filename is relative to one of them, but the parser
  collected all the roots and then applied the first one to every filename. A class belonging to a
  later root was keyed under a path that does not exist, so its coverage never joined against the
  measured file and the file read as uncovered or dropped out of the join. A relative filename now
  takes the first declared root under which that path exists in the scanned tree, which the calling
  skill passes as `CODE_METRICS_SCAN_ROOT` rather than leaving the parser to probe whatever
  directory the session happens to sit in. With no candidate on disk the first root still applies,
  a report declaring one root is resolved without reading the filesystem at all and is unchanged,
  and absolute and drive-qualified filenames keep taking no prefix. The on-disk probe can only tell
  the roots apart when they are relative, or absolute and present on the machine running the audit;
  a report whose absolute roots name the machine that produced it (a CI build) misses every
  candidate and still takes the first root, because rewriting a root from another machine onto the
  local tree needs a mapping the report does not carry.

### Added

- A source root skipped for a reason other than the file being absent, an unreadable directory
  above all, now prints one line to stderr per distinct reason instead of being silently
  indistinguishable from a miss. stdout stays the parsed document alone.

## [0.1.5]

### Fixed

- **A short name in the artifact no longer binds to the wrong function.** Where a coverage
  artifact records a function as `run` rather than as `Alpha.run`, the join fell back to matching
  on the trailing component of the name, and a lone record ending in `run` bound to whichever
  function was measured first. Two `run` methods in one file therefore reported the same coverage,
  one of them out of the other method's region, with nothing in the report to say so: a method
  that never ran read as fully covered, and its CRAP followed. The fallback now places each record
  by the lines the artifact recorded for it and binds it to the function whose declared range
  holds them. An exact name still wins outright and is unchanged, and so is a single record whose
  trailing name no other function in the file shares, since a name nothing contests is not a tie
  to break and an artifact built from compiled output numbers its lines differently from the
  source.
- **An unresolvable short name is now refused rather than guessed.** Where the range cannot
  separate the candidates, because the artifact placed none of them at a line (an lcov `FNDA`
  with no `FN` declaration) or because two of them fall inside the same range, the function is
  left unjoined: the row reads `cov_source: ambiguous` with coverage, line counts, hit, and CRAP
  null, cyclomatic kept from the complexity row, and a `coverage-ambiguous` label, and the lane's
  `coverage` run row turns `partial` and names the functions it could not place, so the document
  cannot settle as `complete` over it. A missing number an operator can see beats a wrong number
  they cannot.

## [0.1.4]

### Changed

- **Three descriptions recovered headroom against the Agent Skills field maximum (#3845).**
  `audit-complexity` (1016), `audit-coverage` (1007) and `principles` (1004) all sat within twenty
  codepoints of the spec's 1024-codepoint `description` maximum. A description is the surface an
  author edits to add a trigger phrase, so each of the three was one ordinary edit away from a
  breach the Skills API rejects at upload. They now measure 963, 968 and 949: 53, 39 and 55
  codepoints recovered. The rewrite cut redundancy, not vocabulary. Every single-quoted trigger
  phrase survives verbatim (7, 7 and 6 phrases), confirmed by check 3 of
  `plugins/skill-quality/scripts/check-skill.sh` against `origin/main` rather than by reading the
  diff, because clipping a description is the failure mode that makes a skill undiscoverable.
  No skill's behavior changed.

## [0.1.1]

### Fixed

- **An out-of-scope package no longer credits a scoped file with its coverage.** A basename is the
  weakest evidence `audit-coverage` accepts when it maps an artifact path onto a scoped file, and
  it was checked for ambiguity only among the scoped files. Two services each shipping a
  `handler.go`, with one of them out of scope, mapped both paths onto the scoped file, and the
  out-of-scope package's covered block was unioned into it: a file that never ran reported 50
  percent. A basename must now also be claimed by exactly one artifact path, counted across every
  artifact of that format, because the skill discovers one artifact per coverage file and two
  services' profiles arrive as two documents. The count is per format, since two formats naming one
  basename are one file measured twice: a Go profile writes the module path the compiler saw while
  an lcov tracefile writes the repository path.
- **A line artifact that measured a file and found nothing no longer reports `null`.** Whether any
  line-measuring artifact had covered a file was inferred from whether the merged line table came
  out non-empty, which cannot tell "measured, found no executable line" from "never measured lines
  at all". The first is a `0` and the second a `null`, so a Go file that an lcov section also
  covered reported `null` where the artifact had a real answer. The fact is now recorded as the
  section is merged.

## [0.1.0]

### Added

- **`audit-size`:** lines per file for a change, a path, or the whole tree, comment-aware through
  `scc` when it resolves and comment-agnostic from a bundled counter otherwise, reported beside a
  cited reference (1000 non-blank lines, the plugin's own number) and never as a finding.
- **The dispatcher and report contract:** scope resolution (change, paths, `--all`), lane detection
  by extension with consumer glob overrides, a collector ladder shipped as data
  (`scripts/collector-ladder.tsv`), and the `code-metrics/v1` JSON document with its
  "Coverage of this run" table, `status` of `complete`, `partial`, or `empty`, and the exit-code
  taxonomy 0/2/3.
- **The configuration cascade:** `.claude/code-metrics.yaml` layered as user-global, team, and
  local overlay with per-key override over bundled defaults, read by a bundled parser for a
  documented YAML subset; the consumer's `.claude/ecosystems/<lane>.yaml` `globs` and `enabled`
  honored for lane detection; `scope.exclude`, per-lane collector overrides validated against
  the ladder, and every reference reported with the layer that supplied it
  (`reference/config.md`).
- **`setup`:** `check` probes the interpreter, each layer (YAML subset, tracked-file guard), the
  resolved references, and every collector adapter; `apply` writes the team layer per key,
  idempotently, without installing anything or touching `.gitignore`.
- **`audit-size` `size.mode: iso-8.2.115`:** the ISO/IEC 5055 §8.2.115 function-percentage form
  as a `function_lines` measure from collectors that report function ranges.
- **`audit-complexity`:** per-function cyclomatic and cognitive complexity and Halstead difficulty
  for TypeScript/JavaScript, Python, Bash, and Go through eight collector adapters (`lizard`,
  `radon`, ESLint's `complexity` rule, `eslint-plugin-sonarjs`, `gocyclo`, `gocognit`,
  `shellmetrics`, `multimetric`), each row carrying its start and end line or a label naming why
  it has none; cyclomatic 20 cites ISO/IEC 5055:2021 §8.2.117 with 10 and 15 selectable.
- **`audit-coverage`:** line coverage per file and per function read from lcov 1.x and 2.2
  (`FNL`/`FNA`), Cobertura, coverage.py JSON (with its 7.6.0 `functions` regions), and Go cover
  profiles, joined to the complexity rows for CRAP per function; artifacts are discovered or
  named, never produced, and a function with no executable lines reports `null`.
- **`audit-duplication`:** clone groups from `jscpd`, `dupl`, or PMD CPD with every instance's
  range, minus the replication a sanctioned-replication registry declares (an exclusion recorded
  in the report, not a suppression).
- **`audit-type-debt`:** the typed-code percentage from `type-coverage` (TypeScript) and mypy's
  `--any-exprs-report` (Python), with a `null` reference because no standard anchors the measure;
  C# reported as not applicable.
- **`principles`:** the metric-literacy router with source-attributed reference files (measures,
  thresholds, CRAP's corrected provenance and the Lewis 2013 mechanism, literature), the
  cross-metric caveats carried once, and gated pointers to the owners of mutation score,
  tautological tests, dead code, coupling, and lint.
- **The dispatcher:** a failed collector probe's stderr is relayed into the run row's reason; a
  `not-applicable` row never withholds `status: complete`; `reference/collectors.md` carries one
  stamped row per collector and artifact format.
- **Change scope from a subdirectory:** the diffed and untracked files are named from the
  repository root and rebased onto the working directory, so a run from a subdirectory keeps the
  whole change (it used to drop every file and report `empty`).
- **Bash floor:** bash 4 or later is required and every entry point says so under an older bash;
  `setup apply` resolves the repository root itself when `--dir` is omitted;
  `CODE_METRICS_HOME` is documented; the setup template is bound to the bundled defaults by a
  test; the coverage join's known limits are in the skill's Gotchas.
- **Reference typing:** a quoted number in a configuration layer (`reference: "20"`) is refused
  by the resolver by key and layer (exit 2; a FAIL `config` row in `setup check`) instead of
  reaching the assembler as a string, and the assembler treats a non-numeric reference as no
  threshold rather than raising.
- **`audit-complexity`:** per-function cyclomatic and cognitive complexity and Halstead
  difficulty through eight adapters (`lizard`, `radon`, ESLint's `complexity` rule,
  `eslint-plugin-sonarjs`, `gocyclo`, `gocognit`, `shellmetrics`, `multimetric`), each row
  carrying its start and end lines or a label naming why it has none; cyclomatic 20 cites
  ISO/IEC 5055:2021 §8.2.117 with 10 and 15 selectable.
- **`audit-duplication`:** clone groups from `jscpd` (every lane), `dupl` (Go), or PMD CPD, with
  a sanctioned-replication registry (design T8) that moves declared clusters into `excluded[]`
  as an exclusion rather than a suppression; the suite carries this repository's
  `hook-utils.sh` cluster as the acceptance case.
- **`audit-type-debt`:** the typed-code percentage per lane from `type-coverage` (TypeScript;
  the probe requires a resolvable `typescript`) and mypy's `--any-exprs-report` (Python); no
  standard or CWE anchors the measure, and C# is reported as not applicable.
- **`principles`:** the metric-literacy router with source-attributed reference files
  (measures, thresholds, CRAP, literature), the cross-metric caveats carried once, and gated
  pointers to the owners of mutation score, tautological tests, dead code, coupling, and lint.
- **Report contract:** a `not-applicable` run row never withholds `status: complete`; a failed
  probe's stderr is relayed into the `unavailable` reason; clone-group rows add
  `summary.duplicated_lines` and `summary.clone_groups`, recomputed through `report.py
  resummarize` after exclusions.
