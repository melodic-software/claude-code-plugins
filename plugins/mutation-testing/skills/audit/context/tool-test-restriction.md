# Tool test restriction

Whether each probed mutation tool can run its mutants against a named test set, and whether it
keeps its no-coverage state (a mutant no restricted test reaches reports NoCoverage) under that
restriction. The audit's exercised scope uses a tool's restriction only when this column reads
`yes`; a tool with `no` or `unknown` runs under the manual protocol with `test-command`. stryker4s,
pitest and infection are not probed and use the manual protocol.

| Tool | Option | Granularity | Coverage/dry-run interaction | Keeps no-coverage | Source | Fetched |
|---|---|---|---|---|---|---|
| stryker-js | `testFiles` (CLI `--testFiles "a.spec.js","b.spec.js"`) | file | Docs: "only tests from these files will be run". `coverageAnalysis` computes coverage in the initial test run and reports mutants without coverage as NoCoverage, but no page states that the initial run is restricted by `testFiles`, so the combination is inferred, not documented. | unknown | https://stryker-mutator.io/docs/stryker-js/configuration/#testfiles-string, https://stryker-mutator.io/docs/stryker-js/configuration/#coverageanalysis-string | 2026-10-01 |
| stryker-net | `test-case-filter` (a `dotnet test --filter` expression, set in the config file: 5.0.0 has no CLI flag for it, though the page lists `--test-case-filter`; `test-projects` selects whole projects). Built and passed as [Running Stryker.NET on a test set](#running-strykernet-on-a-test-set) says | case | Probe #9687 (Stryker.NET 5.0.0, probed 2026-10-29 on Linux with .NET SDK 10.0.403, `coverage-analysis` `perTest`, the `dotnet-test-selection` fixture retargeted to net10.0): the filter applies in the initial coverage run (tests found fell from 5 to 2 with one test project and from 9 to 2 with both), and a mutant reached only by excluded tests reported NoCoverage, not Survived or Killed. With `test-projects` naming one of the two projects that reference the shared library, only that project's tests count for coverage and kills. The docs page does not state this; recheck on a new Stryker.NET release or a change to `test-case-filter` or `coverage-analysis` on that page. | yes | https://stryker-mutator.io/docs/stryker-net/configuration/#test-case-filter-string | 2026-10-29 <!-- portability-ok: measured p17737-au-strykernet-restriction --> |
| mutmut | `pytest_add_cli_args_test_selection` (e.g. `["tests/test_a.py", "-k", "name"]`; mutmut 3.8.0) | file or case (any pytest selection argument) | Docs: mutmut runs the test suite once in the main process to collect stats, then forks one child per mutant; the selection arguments are the ones that choose and deselect tests. The README does not describe a NoCoverage state or how a restricted selection changes the stats run. | unknown | https://github.com/boxed/mutmut | 2026-10-01 |

## `test-command` filter forms

A runner's kind decides whether `test-command` can carry `{tests}`:

- **Path list**: the runner's command line takes test files as arguments. `test-command` is that
  command with `{tests}` as a standalone word where the paths go.
- **Name filter only**: the runner selects tests only by class, method or pattern name. It has no
  `{tests}` form.

Read the kind from the repository's own test configuration and the runner's own help output or
documentation for the version the repository uses. When neither settles it, the kind is unknown and
counts as name filter only. A runner a bundled script drives has its own form and kind, listed
below, in place of these two.

| Ecosystem | Runner | Form | Kind | Source |
|---|---|---|---|---|
| .NET | dotnet test (VSTest runner) | `dotnet test {tests}`, run once per line `scripts/dotnet-test-selection.sh <test file>...` prints: the owning project, then `--filter 'FullyQualifiedName~<Namespace>.<Class>.\|...'` for each top-level class in that project's files, plus `<Class>+` for a class holding nested classes and no trailing dot for a generic one (`~` is contains, `\|` is or; there is no file path form). Keep `--filter` out of `test-command`. A baseline whose filter matches no test refuses: [Running a .NET test set](#running-a-net-test-set) | project and name filter | https://learn.microsoft.com/en-us/dotnet/core/testing/selective-unit-tests, https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-test-vstest <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh --> |

Recheck trigger: a new major release of StrykerJS, Stryker.NET or mutmut, or a change to the named option on its configuration docs page. For the .NET row and [Running a .NET test set](#running-a-net-test-set): a change to the filter syntax on the selective-tests page, or to the project argument or the no-matching-tests exit code on the VSTest `dotnet test` page (both read 2026-10-26). <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->

<!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
## Running a .NET test set

When `test-command` starts with `dotnet test`, the exercised scope runs the bundled <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
`scripts/dotnet-test-selection.sh` ([`exercised-scope.md`](exercised-scope.md) names its path) over the test set, from the directory <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
`test-command` runs in. It prints one already-quoted line per owning project. Every run of the
test set runs `test-command` once per line, with `{tests}` replaced by that line, and any red run
makes the set red. A non-zero exit from the script refuses. A baseline run that reports no test
matching the filter refuses: a filter that matches no test still exits 0, so that baseline can
pass with nothing run. Never run `dotnet test` without a project argument, a baseline included. <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->

## Running Stryker.NET on a test set

When the configured tool is Stryker.NET, the exercised scope runs `scripts/dotnet-test-selection.sh` <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
over the test set from the directory Stryker runs in. A non-zero exit refuses. From its lines it
builds two values: `test-projects`, each line's project; and `test-case-filter`, the lines'
`--filter` expressions joined with `|`, wrapped as `(<existing>)&(<built>)` when the project's
config already sets one. One filter spans every listed project, and each term uses the `~` operator
(its matching rule:
https://learn.microsoft.com/en-us/dotnet/core/testing/selective-unit-tests#syntax, read 2026-10-26; <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
recheck with the .NET row above), so it can take in more tests than the set: a test in another <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
listed project that a term matches, and, for a generic class, whose term has no trailing `.`
(`scripts/dotnet-test-selection.sh`, its `generic == 1` branch, against the nested and plain-class <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
branches, which both add the `.`), any class whose name
the term also matches. Each extra test counts toward coverage and kills, so a mutant the set does
not reach can report Survived or Killed instead of NoCoverage. It writes both values into an
untracked copy of the project's Stryker config file (default `stryker-config.json`; with none, a
file holding only a `stryker-config` section) in the same directory as that file, or the directory
Stryker runs in when there is none, and runs Stryker with `-f|--config-file` naming the copy. Beside
the original, every relative path in the copy resolves as it did before, whichever base Stryker
uses; the page does not name that base. Both values go in the copy because the page does not say
whether a CLI option overrides the config file. The user's config file is never edited; delete the
copy however the run ends.
Sources:
https://stryker-mutator.io/docs/stryker-net/configuration/#test-case-filter-string,
https://stryker-mutator.io/docs/stryker-net/configuration/#test-projects-string,
https://stryker-mutator.io/docs/stryker-net/configuration/#config-file-path (read 2026-10-29).
Recheck trigger: a new Stryker.NET release, or a change to `test-case-filter`, `test-projects` or
`config-file` on that page.
