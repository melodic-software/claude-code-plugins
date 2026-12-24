# code-metrics

A Claude Code plugin that measures the shape of a change and cites where every number comes
from. Lines per file, cyclomatic and cognitive complexity, Halstead difficulty, duplication,
coverage per function with CRAP, and type debt, each as a read-only audit that reads source
files and existing build artifacts, runs an external collector only when one already resolves,
and prints a report whose references carry their provenance. It never runs tests, never edits
code, never installs a tool, and never renders a keep-or-retire verdict. A reference here is a
value to count against, not a bar.

## The skills

| Skill | What it does |
|---|---|
| `/code-metrics:audit complexity` | Per-function cyclomatic and cognitive complexity and Halstead difficulty from whichever collector resolves (`lizard`, `radon`, ESLint rules, `gocyclo`, `gocognit`, `shellmetrics`, `multimetric`), beside the ISO/IEC 5055 §8.2.117 reference of 20 with 10 and 15 selectable; cognitive and Halstead carry no standard threshold. |
| `/code-metrics:audit size` | Lines per file (total, blank, comment, code through `scc`; total and non-blank from a bundled counter otherwise) beside a cited reference; `size.mode: iso-8.2.115` adds the ISO function-percentage form; `--check` with `size.check` set (off by default) fails a changed file that crossed the reference. |
| `/code-metrics:audit-duplication` | Clone classes (the detector's pairs merged; duplicated lines and tokens, every instance's range) from `jscpd`, `dupl`, or PMD CPD, rolled up per language and per directory, minus the replication the repository declares in a sanctioned-replication registry (a path-within-plugin, or a `canonical -> copies` cluster line), which is an exclusion, not a suppression. A file over the size cap is reported as skipped, never silently dropped. |
| `/code-metrics:audit-coverage` | Line coverage per file and per function read from the artifacts a build already produced (lcov 1.x and 2.2, Cobertura, coverage.py JSON, Go cover profile), plus CRAP per function from the complexity rows; it never runs a test, a missing artifact is a visible warning, and a function with no executable lines reports `null`, never zero. |
| `/code-metrics:audit type-debt` | The typed-code percentage per file and per language: `type-coverage` for TypeScript, mypy's `--any-exprs-report` for Python; no standard or CWE anchors the measure, so the reference is `null` by design. C# is reported as not applicable. |
| `/code-metrics:audit-suppressions` | Every lint and type-checker suppression (ESLint, TypeScript, `noqa`, mypy, pylint, Pyright, Ruff, ShellCheck, C# pragmas and attributes, `nolint`, PowerShell attributes, markdownlint, RuboCop, Java `@SuppressWarnings` and the other tools its skill page links) in the change's added lines, a path, or the tree, each with its rule ids and reason and whether it is justified (a reason, plus a rule id where the tool can name one); rule ids listed in `suppressions.correctness_rules` are marked. The bundled scanner's `--count` prints the counts for a CI ceiling. |
| `/code-metrics:principles` | Metric literacy: what each measure can and cannot tell you, where every reference value came from, CRAP's corrected provenance, the cross-metric caveats (carried once, here), and gated pointers to the plugins that own mutation score, tautological tests, dead code, coupling, and lint. |
| `/code-metrics:setup` | `check` probes the interpreter and every configuration layer, and runs one measure per collector on a bundled fixture; `apply` writes the tracked team configuration per key, idempotently, and never installs a tool. |

## Works in any repo

Languages are detected from file extensions (TypeScript/JavaScript, Python, Bash, Go, and C#, whose
complexity language is deferred and reported as such). Every other text file, markdown, JSON, YAML,
PowerShell, a `Makefile`, lands in the catch-all `other` language, which carries a line count and
nothing else: `audit size` measures it, and every other measure reports it as not applicable.
When the consuming repository tracks `docs/conventions/ecosystems/<language>.yaml` files, or its
organization's `<language>.org.yaml` files beneath them, their `globs` override the bundled map for that language. Two scopes are first-class: the default is the change,
files that differ from the merge-base with the default branch plus uncommitted and untracked
files, and `--all` is the whole tree (every tracked or untracked-but-not-ignored file); explicit
paths narrow either. Nothing depends on a framework, a build system, or the publisher.

## Requirements

- **Bash 4 or later and Python 3.10 or later, on Windows 3.12 or later** (`python3`, `python`, or
  `py -3`), plus `git` for change scope. On Windows an older Python
  [looks for programs in the working directory first](https://docs.python.org/3/library/shutil.html#shutil.which),
  so it could run a program of the audited repository. macOS ships bash 3.2, so install a current
  bash (`brew install bash`); Windows needs Git Bash. Every entry point checks the bash version and
  stops with that remediation. Python is required for correctness: every entry point stops with a
  remediation message when it is absent. `/code-metrics:audit-suppressions` needs Python 3.11 or
  later and exits 2 with a one-line message below it.
- **Collectors, all optional.** A language whose collector is absent reports `unavailable` with the
  install hint and the run continues; nothing is installed on your behalf.

| Collector | Used for | Install |
|---|---|---|
| `scc` | comment-aware line counts, every language | `go install github.com/boyter/scc/v4@latest`, `brew install scc`, or a release binary |
| `lizard` | cyclomatic complexity and function ranges for TypeScript/JavaScript, Python, Go | `pip install lizard` or `pipx install lizard` |
| `radon` | Python cyclomatic complexity, Halstead, function ranges | `pip install radon` |
| `eslint` with the core `complexity` rule | TypeScript/JavaScript cyclomatic complexity when ESLint is wired | `npm install -g eslint` |
| `eslint-plugin-sonarjs` | TypeScript/JavaScript cognitive complexity | `npm install -g eslint`, and `npm install --save-dev eslint-plugin-sonarjs` in the repository |
| `gocyclo`, `gocognit` | Go cyclomatic and cognitive complexity | `go install github.com/fzipp/gocyclo/cmd/gocyclo@latest`, `go install github.com/uudashr/gocognit/cmd/gocognit@latest` |
| `shellmetrics` | Bash cyclomatic complexity | one POSIX shell script from github.com/shellspec/shellmetrics, placed on `PATH` |
| `multimetric` | Halstead difficulty in every language; Bash cyclomatic as a labeled approximation | `pip install multimetric` |
| `jscpd` | duplication in every language | `npm install -g jscpd` |
| `dupl` | Go duplication | `go install github.com/mibk/dupl@latest` |
| PMD CPD | duplication for the non-shell languages when `jscpd` is absent | the PMD 7 distribution or `brew install pmd` (needs a JVM) |
| `type-coverage` | TypeScript type coverage; needs a resolvable `typescript` in the project | `npm install -g type-coverage typescript`, and `npm install --save-dev typescript` in the repository |
| `mypy` | Python `Any`-expression report | `pip install mypy`, `pipx install mypy`, or `uv tool install mypy` |

A copy of `eslint`, `jscpd` or `type-coverage` in the audited repository's `node_modules` runs only
when you allow it: see [The repository's own tools](reference/config.md#the-repositorys-own-tools).

Python has no maintained cognitive-complexity collector and Bash has none for cognitive
complexity or function ranges; those rows report `unavailable` with the validation date, and the
run continues.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install code-metrics@melodic-software
```

## Configuration

Everything tunable resolves through three layers with per-key override, listed in
[`reference/config.md`](reference/config.md#layers-and-merge-form): your own `userConfig` file
(the YAML file the `config_file` option below names), the tracked team file, and a gitignored
personal override, all checked by [`schemas/code-metrics.schema.json`](schemas/code-metrics.schema.json).
Every key has a bundled default
(`scripts/config-defaults.json`), so the plugin works with no configuration at all; the one
opinionated default is `scope.exclude`, which drops `node_modules`, `vendor`, `dist`, and `build`
directories at any depth and reports what it dropped, and a team file that sets the key replaces
the list whole. The consumer's
`docs/conventions/ecosystems/<language>.yaml` files, over its organization's `<language>.org.yaml`
files, override language detection with their `globs` and `enabled` when tracked. References ship with their provenance: cyclomatic 20 cites ISO/IEC 5055:2021
§8.2.117; the 1000-line file default is the plugin's own number and says so. Files are written in
a documented YAML subset (block style, flow sequences of scalars, no flow mappings). Every key:
`reference/config.md`; `/code-metrics:setup` writes the team layer and probes the collectors.
Where each layer lives across this marketplace's
plugins: [config locations](reference/config-locations.md).

## The report

Every audit prints one `code-metrics/v3` JSON document (`--json`) or its markdown rendering. The
document opens with a "Coverage of this run" table naming, per language and measure, the collector
used or the reason none did, and a `status` of `complete`, `partial`, or `empty`, so a run that
measured nothing can never read as green. The markdown table shows each function once with every
collector's values on that line: every row over a reference first, then the next 20, never past 200 rows; every
markdown run also writes the whole document to
`<CLAUDE_PLUGIN_DATA>/reports/<state-key>/<skill>-<stamp>.json` (`CLAUDE_PLUGIN_DATA` falls back to
`~/.claude/plugins/data/code-metrics`, and an inherited value that names another plugin is ignored)
and names the path, so the rows past the cap need no second
run. The state key names the project, so one project's runs share a directory and its newest 20
documents per skill are kept; when the key cannot be derived no document is kept and the cap line
says to re-run with `--json`. `CODE_METRICS_REPORT_DIR` overrides the directory. These documents
hold the only copy of the rows the table leaves out, and Claude Code deletes the plugin data
directory when the plugin is uninstalled from its last scope unless `--keep-data` is passed, so
copy out any report you need first. A repository that declares its deliberate replication in a registry
(`scope.registries`) sees each replicated function once, with the copy count beside the path.
Measured paths are relative to the document's `root`. Field reference:
`reference/report-schema.md`. Tool provenance stamps: `reference/collectors.md`.

## Getting a first artifact

`audit-coverage` reads what a test run already wrote and never runs one. When it finds no
artifact, every language is `unavailable`, the report lists the paths searched, and its last line
points at this table. One command per language produces an artifact the next run can read. Each row
restates a producer's documented default, verified against the page in its Basis column on
2026-09-12; the producer's page wins over the row. Recheck trigger: a release note or changelog
entry of that producer naming the flag or the output path in its row, or a read-time fetch of the
Basis page that no longer states what the row does; either re-derives the row from the page and
refreshes the date.

| Language | Producer | Command shape | Writes | Basis |
|---|---|---|---|---|
| TypeScript/JavaScript | vitest | `npx vitest run --coverage --coverage.reporter=lcov` | lcov `.info` at `coverage/lcov.info`, auto-discovered | [Vitest coverage guide](https://vitest.dev/guide/coverage.html), `coverage.reporter` |
| TypeScript/JavaScript | jest | `npx jest --coverage` | lcov `.info` at `coverage/lcov.info`, auto-discovered; the default `coverageReporters` list carries `lcov` | [Jest CLI](https://jestjs.io/docs/cli), `--coverage`; [Jest configuration](https://jestjs.io/docs/configuration), `coverageReporters` default `["clover", "json", "lcov", "text"]` |
| TypeScript/JavaScript | c8 or nyc, over any test runner | `npx c8 --reporter=lcov <test command>` | lcov `.info` at `coverage/lcov.info`, auto-discovered | [c8 README](https://github.com/bcoe/c8#readme), `--reporter`, which takes any [Istanbul reporter](https://istanbul.js.org/docs/advanced/alternative-reporters/), `lcov` among them |
| Python | coverage.py | `python -m coverage run -m pytest && python -m coverage json` | coverage.py JSON at `coverage.json`, auto-discovered; `coverage xml` writes `coverage.xml`, also auto-discovered; `coverage lcov` writes `coverage.lcov`, which needs `--artifacts` | coverage.py command pages [`run`](https://coverage.readthedocs.io/en/latest/commands/cmd_run.html), [`json`](https://coverage.readthedocs.io/en/latest/commands/cmd_json.html), [`xml`](https://coverage.readthedocs.io/en/latest/commands/cmd_xml.html), [`lcov`](https://coverage.readthedocs.io/en/latest/commands/cmd_lcov.html) |
| Python | pytest-cov | `pytest --cov=<package> --cov-report=json` | coverage.py JSON at `coverage.json`, coverage.py's default name for the `json` report, auto-discovered; `--cov-report=json:<path>` moves it | [pytest-cov reporting](https://pytest-cov.readthedocs.io/en/latest/reporting.html), `--cov-report`; the default file name is coverage.py's, per its [`json`](https://coverage.readthedocs.io/en/latest/commands/cmd_json.html) page |
| Bash | kcov | `kcov <outdir> bash <test script>` | Cobertura-compatible XML under `<outdir>`; pass the `cobertura.xml` it writes with `--artifacts` | [kcov README](https://github.com/SimonKagstrom/kcov#readme), "Kcov will also write cobertura-compatible XML output" |
| Go | `go test` | `go test ./... -coverprofile=coverage.out` | Go cover profile at the path `-coverprofile` names; `coverage.out` and `cover.out` are auto-discovered; file rows carry the statement ratio, function rows need a line artifact too | [`go` command, testing flags](https://pkg.go.dev/cmd/go#hdr-Testing_flags), `-coverprofile` |
| C# | coverlet, as the `dotnet test` collector | `dotnet test --collect:"XPlat Code Coverage"` | Cobertura XML at `TestResults/<run id>/coverage.cobertura.xml`; pass it with `--artifacts`. The C# complexity language is deferred, so the language reports file rows and no CRAP | [coverlet VSTest integration](https://github.com/coverlet-coverage/coverlet/blob/master/Documentation/VSTestIntegration.md), `--collect:"XPlat Code Coverage"` |

Auto-discovered means the output lands on one of the well-known names the run looks for with no
`--artifacts` (`coverage/lcov.info`, `lcov.info`, `coverage.xml`, `cobertura.xml`, `coverage.json`,
`coverage.out`, `cover.out`, at most two directory levels below the repository root); anything else
is named explicitly or listed under `coverage.artifacts` in the configuration.

## Testing the plugin

The Python suites are the `test_*.py` files beside the scripts they cover, and `python3 -m pytest -q`
from this directory runs all of them. Add `-o tmp_path_retention_policy=none` so pytest deletes each
test's `tmp_path` directories instead of keeping the last three runs under `$TMPDIR/pytest-of-<user>`.
To measure them, run the same command under coverage.py from this directory:

```shell
python3 -m coverage run -m pytest -q -o tmp_path_retention_policy=none && python3 -m coverage json
```

The `.coveragerc` here sets `source = .`, so every module under the plugin is reported whether or
not a test imported it, and `patch = subprocess` (coverage.py 7.10 or later), so the scripts the
suites drive at their command line, `join.py` and the parsers among them, are measured in their
child interpreters instead of reading 0 percent. The patch leaves one data file per process;
`coverage json` combines them on its own from coverage.py 7.14, and an older release needs
`python3 -m coverage combine` between the two commands. The run writes `.coverage` and
`coverage.json` into this directory, both ignored by git, and `coverage.json` sits two levels
below the repository root, where `/code-metrics:audit-coverage plugins/code-metrics` run from the
root auto-discovers it.

## Listing budget

Every skill description in a session shares one listing budget, and Claude Code drops the
least-invoked descriptions first when it overflows. Measured with
`plugins/skill-quality/scripts/check-listing-budget.sh` over every marketplace plugin's skills on
2026-11-03, this plugin adds five listing-eligible descriptions (`setup` is model-hidden and costs
nothing) at these estimated sizes:

| Measurement | Characters |
|---|---|
| Marketplace aggregate before this plugin | 139,091 |
| Marketplace aggregate with this plugin | 141,819 |
| This plugin alone | 2,728 |

The aggregate is an upper-bound estimate against the documented 8,000-character fallback; a
consumer who installs only this plugin sits well inside it, and `/doctor` reports the resolved
figure for a live session.

## Known gaps

- Bash has no collector for cognitive complexity or function ranges, and Python none for cognitive
  complexity; those rows report `unavailable` with the validation date rather than a number.
- C# is counted and its duplication measured, but its complexity language is deferred to a native
  collector and its type debt is reported as not applicable.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `config_file` | file | *(none)* | Path to your own code-metrics YAML file, the layer that applies in every repository, under the team file and your personal override. Same keys as docs/conventions/code-metrics.yaml. Unset: no user layer. |

### How to set these

Set the options above for `code-metrics@<marketplace>`, replacing `<marketplace>` with the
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
