# CI runner routing

A job on Linux x64 names a runner role, not a machine:
`${{ vars.RUNNER_ROLE_<ROLE> || 'ubuntu-24.04' }}`. The roles are:

- `LIGHT`: short jobs (15 minutes or less) with no stored secret and no write
  permission except `issues` and `pull-requests`.
- `BUILD`: longer or heavier jobs with the same credential limits.
- `AGENT`: jobs that run a model with model credentials.
- `HOSTED_LIGHT` and `HOSTED_BUILD`: the same sizes for jobs that hold any other
  credential.

This repository is public and cannot read the organization role variables, so
every role falls back to `ubuntu-24.04` here, which is free for public
repositories. A job on another platform names its GitHub-hosted machine:
`ubuntu-24.04-arm`, `windows-2025` or `macos-26`. Several selection, lint and
test jobs in `.github/workflows/pr-require-checks.yml` run on
`ubuntu-24.04-arm`. The `check-hook-budget-linux` job in
`.github/workflows/pr-require-checks.yml`
runs the Linux git-hook time budget and excluded pre-commit hook jobs on
`ubuntu-24.04-arm` and gates `ci-status`. The `check-hook-budget-windows` job
in `.github/workflows/pr-require-checks.yml` times the git hooks in Git Bash on
`windows-2025` and gates `ci-status` on weekly `schedule` and manual
`workflow_dispatch` runs; on pull requests, the Windows git-hook time budget
runs informationally as `check-hook-budget-windows-pr` in
`.github/workflows/pr-test-platforms.yml`.
The informational Windows lane `test-windows` runs `windows-2025` in its own
workflow, `.github/workflows/pr-test-platforms.yml`, and that workflow's
informational `test-macos-planning-shared`
job runs `macos-26`. Both run one job per lane
of `scripts/test-windows-plan.txt`. The organization's
runner-policy engine refuses a governed fleet label here outright, reporting
`public-self-hosted-routing`. There is no observer credential and no
self-hosted exception inventory in this repository.

## Configuration contract

No `.github/runner-policy.json` is needed here: the standards `runner-policy`
engine applies its built-in public hosted-only default (`visibility: "public"`,
`selfHostedCi: false`, empty `exceptions`) when the file is absent and the live
repository-visibility evidence is `"public"`, and fails closed otherwise. A
visibility change must therefore land together with an explicit
`.github/runner-policy.json` and the matching posture change in this
repository's workflows.

Workflow source contains no organization runner label, host name, or GitHub
App identifier. Each reusable workflow from `melodic-software/ci-workflows` is
called at `@main` and has an approved contract in
[`components/runner-policy/policy.json`](https://github.com/melodic-software/standards/blob/main/components/runner-policy/policy.json)
of `melodic-software/standards`, which `PR Run Checks` (`check-workflow-policies`)
reads at the run's standards commit. No call passes a machine: a caller may pass
a runner role (for example `PR Run Checks` passes `BUILD`), or leave each shared
job to its own role.

## Routing and failure behavior

The `ci-status` required check depends on every **required** workload lane
(the `needs:` list of the `ci-status` job in
`.github/workflows/pr-require-checks.yml`) and requires
each result to be `success`, failing closed through execution
(`!cancelled()`, never a success-guard, so a skipped lane cannot report
success to branch protection). The one exception
is an ordered skip: a lane the change gives
no work skips as a job, and `ci-status` counts that skip as `success` only when
`select-tests` succeeded and the `run_<row>` output that its `Aggregate lane results`
step's `scope-map` in `options-json` maps to that lane is `false`; any other
skip stays red. The selection trace (`scripts/selection-audit.sh trace`) runs
in `verify-test-scope`, partitioned by `selection_partitions` (`scope-1..scope-N`).
On a draft pull request every lane but
`select-tests` carries a draft gate (pinned by
`scripts/check-docs-only-gate.sh`), so a draft run lints and tests nothing, and
its `ci-status` fails: the `Aggregate lane results` step sets `draft: refuse`,
and the `Note a draft` step says how to clear it. Marking the pull request ready
starts a new run with the full checks on the same SHA. A merge through the queue
also waits for the merge-group run: when `vars.QUEUE_REUSE_ENABLED` is `'true'`
and `check-earlier-pass` finds a passing pull-request run for the identical
commit tree and base commit, `select-tests`, `pr-run-checks`, and the downstream
workload lanes are skipped while `ci-status` reuses that earlier pass (which
already passed `pr-run-checks` and every required lane) and still enforces the
hold, kill-switch, and pull-request review verdict checks; otherwise the
merge-group run executes `pr-run-checks` and every affected lane. `test-windows`
is deliberately outside that
aggregate, as an informational platform lane. It runs in
its own workflow because nothing gates on it and, inside
`pr-require-checks.yml`, it was the
longest job in the run: time-to-green is measured to the run's completion, so an
advisory lane was setting the number. Its `on.paths` filter lists the platform-test
workflow, `.github/actions/check-commit-delta/**`, `.github/actions/run-platform-lane/**`,
`.github/actions/pr-require-checks/check-hook-budget-windows/**`,
`.github/scripts/pr-require-checks/fetch-diff-base.sh`,
`.github/scripts/pr-require-checks/run-hook-time-budget.sh`,
`.github/requirements-ci.txt`, `.python-version`, `lefthook.yml`,
`.lefthook/**`, and the top-level `scripts/**`, `lib/**`, and `plugins/**`
trees, so a diff outside those paths starts no Windows or macOS run. Inside a
run, its `select-tests-windows` job runs the same planner over the same
diff, and a Windows step runs only when the change selects its suite
(`scripts/test-windows-plan.txt`), counting no changed path that
`scripts/test-windows-inert-paths.txt` lists. On pull requests, `check-hook-budget-windows-pr`
reports Windows hook timings when
the budget applies. At 09:17 UTC, `check-delta` skips
the platform lanes if `main` has not moved since the last passing scheduled run.
A dispatch, a change to the workflow, or a scheduled run after `main` moves runs
every platform test step. The
metadata checks (Conventional Commits title,
`do-not-merge` label, issue linkage) run
in the separate `PR Check Contract` job of
`.github/workflows/pr-check-contract.yml`, which also runs when a pull request is
edited, labeled or unlabeled. Fork pull requests receive no secrets and
no automated review, by design.

On a ready pull request and in the merge group, `ci-status` also requires a passing
Review Pull Request verdict (`Review Pull Request / Publish Pipeline Verdict` from
`.github/workflows/on-pull-request-review.yml`) on the head, in its
`Require review pull request verdict on this head` step, through
`melodic-software/ci-workflows`'s shared `require-review-verdict` action
configured from main's tip. The
script fails closed for a fork head and accepts no verdict from another head.
It also accepts no verdict from a review that recorded another base branch than
the pull request's (the merge group's in the queue), so a retargeted pull
request waits for a new review of its head. Without a `do-not-merge` hold,
closing and reopening the pull request, or adding and then removing that label,
starts one. A Dependabot pull request that the Dependabot policy classifies as
auto-tier and a verified release
pull request need no review, but their newest finished one still counts.

Workflow, job and step names follow the org naming lint
([github-actions-conventions](https://github.com/melodic-software/standards/blob/main/components/github-actions-conventions/README.md)),
which `lint-repo` runs. The gate job `ci-status` shows as
`CI Status`, the check the ci-gate ruleset requires. `lint-repo` lints the
repository as a whole (text
hygiene, the CI configuration, the docs conventions); `lint-shell` runs
ShellCheck (4-way sharded as `1/4..4/4` on whole-tree or large diffs, single
`1/1` shard on small
PR diffs) and the gates that read shell source; `check-plugins` holds the
plugin manifests, changelogs, hook declarations, the counter ceilings and the
shared-library bump checks; `check-hook-budget-linux` holds the Linux git-hook
time budget and excluded pre-commit hook jobs. It runs in parallel with `check-plugins`
and skips tool setup only when the budget and plugin hooks are out of scope and
`lefthook.yml` has no pre-commit exclusions.
`check-catalog` holds the plugin checks that read
the root npm install (`claude plugin validate` and the rendered-view HTML
assets) with the shared-library copy and declared-prerequisite gates beside
them, split from `check-plugins` to keep each under its 3-minute work budget;
`check-skills` holds the skill
and eval contracts, check 25 included; `test-bash`, `test-python` and
`test-node` run the shell suites, the Python suites and the Node packages the
change selects, and each skips when it has none. A domain is its own job only
when that shortens the critical path by more than a job's fixed cost (about
15 s bare, about 40 s with a toolchain), when a job that outgrows its timeout
is split, or, for the test lanes, when it lets a
change that touches none of its ecosystem start no runner for it. Every gate
keeps its step name and its `id`, which is its aggregator key. `lint-repo`,
`lint-shell` and `check-plugins` each feed exactly their own gate steps to
`aggregate-hygiene-results.sh`, and `check-skills` feeds its own to
`.github/capabilities/pr-checks/aggregate-hygiene.ts`.

## What each event tests

The `select-tests` job resolves one diff base, published as `lane_base`, and every
diff-scoped step diffs against it:

- **Pull request:** the base branch. The contract suites are the affected
  selection (`scripts/affected-tests.sh`), and ShellCheck lints the changed
  shell files plus every shell file that names a changed library, directly or
  through another (`scripts/select-shell-lint-files.sh`).
- **Merge group:** `check-earlier-pass` first checks whether
  `vars.QUEUE_REUSE_ENABLED` is `'true'` and an earlier passing pull-request run
  already tested the identical commit tree on the same base commit. When it
  reuses that pass, `select-tests`, `pr-run-checks`, and the downstream workload
  lanes skip while `ci-status` still runs (enforcing the hold, kill-switch, and
  review-verdict checks and accepting the skipped workload lanes via
  `earlier-pass-job` because the reused run already passed `pr-run-checks` and
  every required lane); `check-plugins` also enforces
  `CHANGELOG_PARITY_COLLISIONS` as blocking on `pull_request` whenever
  `QUEUE_REUSE_ENABLED` is `'true'`, and `--check-release` runs on the
  `release/plugins` pull request. When reuse does not apply (disabled, or `main`
  moved), `pr-run-checks`, `select-tests`, and every affected lane run fresh
  against `github.event.merge_group.base_sha`, including `--check-release` on a
  release merge group. The queue merges a commit only after this run passes on
  it, so main's commits carry its checks. The detect-changes groups read only a
  pull request's files and report true here; the
  check-25 scan diffs its own inputs instead.
- **Push to `main`:** no run, in `pr-require-checks.yml` or
  `pr-test-platforms.yml`. Commits normally reach `main` through the merge queue,
  whose merge-group run already tested that SHA.
- **Weekly schedule (Monday 09:17 UTC) and dispatch:** the whole tree. That means
  the full contract corpus, the whole-repository ShellCheck, and the check-25
  scan over every skill. This run catches what a diff cannot show: a suite that
  asserts against the live tree, or a dependency the selector does not see.

Whole-tree gates whose verdict depends only on their own inputs are scoped the
same way on a diff: markdownlint lints the changed markdown (its download is
cached), the eval-quality lint reads the eval set of every skill directory the
diff touched (a set's `files` entries resolve anywhere in it), `claude plugin
validate` runs for the touched plugins, the manifest and workflow schemas run
when their filter group matched, and the skill-count, eval-coverage and
fixture-isolation scans skip when none of their inputs changed. Each falls back
to the whole tree when there is no diff base
or `pr-require-checks.yml` changed, and the
scheduled run scans everything. Replayed on 20 recent pull requests, every
skipped or narrowed scan landed on a whole-tree success. Rule 8 of
[check placement](../lib/references/check-placement.md) says which Lint Repo
gates are scoped this way.

`select-tests` also plans the test lanes, once, with `scripts/plan-test-lanes.sh`:
each selected suite goes to the lane of its ecosystem (a Node suite with a
sibling `.test.sh` runs through it in `test-bash`), `test-bash` gets one to
twelve partitions of about 120 suite-seconds each and `test-python` one to six
partitions of about 180, packed longest first from the measured seconds in
`scripts/suite-seconds.txt`, and each partition installs only the optional
toolchains (such as the animation wheels and the DuckDB CLI) its suites need.
`test-node` runs the Node packages the change reaches on one to eight partitions
of about 140 package-seconds each, packed the same way.
An UNMAPPED code file adds the whole corpus of its language; unmapped data adds
nothing, since no suite reads it, and is still counted. A Python pin runs every
Python suite, a Node pin every Node package, and a change to
`.github/workflows/pr-require-checks.yml`, the `select-tests` action or
`.github/capabilities/pr-checks/plan-test-lanes.ts`
runs every suite of every lane. A
test lane's own action or runner file runs only that lane's whole corpus, and
`install-partition-toolchains.ts` or `resolve-partition-flags.ts` in
`.github/capabilities/pr-checks/` runs the whole Bash and Python corpora. Keep
whole-corpus triggers in minimal standalone PRs rather than bundling them with
multi-file refactors so review rounds do not repeatedly pay full-corpus CI.
`lint-shell` skips when the change touches none of its inputs
(the `lint_shell` filter group: shell and Python source, hook and bin
directories, skill and agent markdown, its gates and their baselines).

A suite that scans a directory never names the file that changed, so it
declares what it reads in a `test-scope:` header comment, and the selector's rule
[R8](#selection-rules) selects it for any changed file matching the glob.
`scripts/affected-tests.sh --help` lists the flags, including `--replay`, which
shows a selector change's effect on recent main commits.

### Selection rules

`scripts/affected-tests.sh` selects a suite when the changed file is code the
suite runs or loads, or data the suite (or code it runs) reads. Each rule finds
that relation from text and paths, and says no when the text does not show it.
"Names" is defined under [Matching](#matching), [Ambiguous names](#ambiguous-names)
and [Comments](#comments) below.

- **R1 self.** A changed suite selects itself, in any ecosystem.
- **R2 co-located.** `<dir>/<stem>.<ext>` selects the sibling suites covering
  it under each ecosystem's naming: `<stem>.test.sh`, `<stem>.test.js`,
  `<stem>.test.mjs`, `<stem>.test.ts`, `<stem>.Tests.ps1`,
  `<dir>/test_<stem>.py` and `<dir>/tests/test_<stem>.py`, the Python forms
  also with `-` folded to `_`.
  Every match is taken. pytest loads a `conftest.py`, and Python an
  `__init__.py`, with no mention, so either selects every `test_*.py` at or
  below its directory.
- **R3 same language.** A file in the changed file's language that names it is
  a dependent, and R1, R2 and R3 apply to it in turn, with no depth cap; this
  carries a library change out to what sources it. A Python `import`/`from`
  line names `<stem>.py` for each dotted component equal to the stem, and a
  name after `from m import` names `name.py` only when `m`'s package directory
  holds it. The module must sit under the importer's plugin or lib root
  (`plugins/<p>/`, `lib/<l>/`, `.github/scripts/<x>/`); an importer outside
  every root reaches the whole tree. An ambiguous stem resolves only to the
  module of its name in the nearest directory, from the importer up to that
  root, that holds one.
- **R4 other language.** A file in another language counts only where the
  naming line runs or loads the file: an interpreter or process API on the line
  (`bash`, `sh`, `python3`, `node`, `pwsh`, `source`, `subprocess`, `spawn*`,
  `exec*`, ...), or a path to the file rather than its bare name. A chain takes
  at most one such transition. A data file (any extension that is not code)
  reaches code of every language that names it, and that first step spends no
  transition.
- **R5 shared lib.** The `src` of a `scripts/sync-*.sh` selects every path in
  that script's published `copy` list, then R2, R3 and R4 on each copy. The
  copy set is derived from `--print-manifest` on every run, since the manifests
  are what CI's sync lanes enforce.
- **R6 sync script.** A changed `scripts/sync-*.sh` selects its own co-located
  test plus everything its published `src` selects.
- **R7 path class.** A path under `plugins/autonomy/reference/` selects the
  plugin-contract validator's suite, which bans vendor names across that
  directory without naming any file in it.
- **R8 declared scope.** A suite that enumerates a directory of the live tree
  (a `grep -r`, a `find`, a glob) or builds a path from parts declares what it
  reads in its leading comment block, before any code or docstring, in lines of
  `# test-scope: plugins/github/* scripts/x.sh` (`// test-scope:` in
  `.test.js`, `.test.mjs` and `.test.ts` suites). A changed file matching a
  glob selects the suite and counts as mapped. The globs use the dialect of
  `scripts/affected-tests-no-suite.txt`: matched against the repo-relative
  path, `*` crosses `/`, and a `#` after them starts a comment. A glob matching
  no file fails the run that changes its suite.
- **R9 wrapper.** A selected `<stem>.test.js`, `<stem>.test.mjs` or
  `<stem>.test.ts` whose directory holds `<stem>.test.sh` selects that wrapper
  too, since CI runs such a suite only through its wrapper. Applied after every
  other rule, before `--shard`.
- **R10 package scope.** Node reads a `package.json` for every bare import and
  `#` subpath import in its package scope ([resolution
  algorithm](https://nodejs.org/api/esm.html#resolution-algorithm-specification)),
  so a changed `<dir>/package.json` seeds the walk with each non-test `.js`,
  `.mjs`, `.cjs`, `.ts` or `.tsx` file under `<dir>`, short of `node_modules/`
  and any nested `package.json`, that imports or requires a dependency the
  manifest declares at the diff base or now, and with each `.js`, `.mjs`,
  `.cjs`, `.ts` or `.tsx` file (suites included) in that scope that imports,
  requires or `import.meta.resolve`s a `#` subpath the manifest's `imports` map
  declares; R1, R2, R3 and R4 then apply to each. Needs `jq`.

#### Matching

One file names another when the other's basename stands in a line as a whole
path token: bounded on both sides by a character outside `[A-Za-z0-9_.-]`. `/`
is outside that class, so a path-qualified mention names the file. A trailing
run of `.` is sentence punctuation and is dropped, and so is a leading run of
`-`, `+`, `=`, `?` or `.`, so `${TARGET:-<name>}` and `...<name>` name
`<name>`. A basename buried inside a longer token (`handoff-paths.json` against
`paths.js`) is not a mention: a substring match there would be false coverage, a
file nothing covers coming back mapped. A basename with a character outside the
class keeps the substring test rather than losing its coverage.

A relative path in quotes in Node code that ends in `.js`, `.jsx`, `.mjs` or
`.cjs` also names the TypeScript files that TypeScript's
[file extension substitution](https://www.typescriptlang.org/docs/handbook/modules/reference.html#file-extension-substitution)
tries for it, resolved from the directory of the file that holds the path:
`"../core/clock.js"` names `core/clock.ts`, `core/clock.tsx` and
`core/clock.d.ts`. A relative path in quotes that ends in a TypeScript extension
is resolved the same way, so `"../index.ts"` names that one file.

`plugin.json`, `marketplace.json`, `hooks.json`, `settings.json`,
`package.json`, `package-lock.json`, `CHANGELOG.md` and `LICENSE` select no
suite through a mention: a suite that reads one reads its name or version, and
the manifest, changelog and catalog gates own those files. Only R1, R2, R8 and,
for `package.json`, R10 reach a suite from them; anything else is on the
no-suite list.

#### Ambiguous names

A basename two or more files carry, the structural docs (`README.md`,
`SKILL.md`, `AGENTS.md`, `CLAUDE.md`, `index.md`), and `index.ts` name a
specific file only when the mention resolves to it. So does a one-word basename,
one with no `.`, `-` or `_` (`git`, `CODEOWNERS`), because lines that have
nothing to do with the file hold the same word. Any mention from the file's
own directory resolves. A bare name resolves
from a directory above the file when no other
file of that name sits below that directory (`FIXTURES / "questions.json"`),
and never otherwise. A path resolves when it ends in the shortest suffix of the
file's path, two components or more, that no other file of that name ends in,
or in the file's path relative to a directory below the repository root that
holds both files, when that relative path has a directory in it
(`$SCRIPT_DIR/lib/x.sh` from a script beside `lib/`,
`$PLUGIN_DIR/skills/interview/SKILL.md` from inside the plugin). A path that
spells only the name (`$SKILL_DIR/SKILL.md`) or is relative to the root alone
(`$ROOT/.github/workflows/pr-require-checks.yml`) does not resolve: tests build
the same path under a temporary directory as often as they read the real file,
so a suite that reads such a file declares it (R8), and so does one that reaches
it only by putting its folder on `PATH`. R5's shared-library copies are the
exception and keep the plain rule: they share a basename on purpose and change
together with their source.

#### Comments

A line that is only a comment (`#` in shell, Python and PowerShell; `//`, `/*`
or a `*` continuation in Node) names nothing, in suites and in code alike. A
`# shellcheck source=` directive and a JSDoc type import (`@import`,
`import('...')`) are read by tools and still count. A trailing comment on a
shell, Python or PowerShell code line (a `#` outside quotes after a blank)
names nothing either, but a trailing comment on a Node line, or on a Python
`import`/`from` line, still counts: `import transcript_reader  #
scripts/transcript_reader.py` is how a module import names its file. A shell
output redirect's target (`>file`, `>>"$dir/file"`) names nothing: a suite that
seeds a fixture writes that name and reads nothing.

## Toolchain integrity

The plugin-gate toolchain is identical everywhere it runs. Node executables
are integrity-locked in `package-lock.json`, Ruff is pinned to the Ubuntu x64
wheel and SHA-256 in `.github/requirements-ci.txt`, and Dependabot tracks both
dependency roots. CI consumes those manifests with `npm ci` and hash-required
`pip`, never mutable global installs.

Locally, lint Python through `scripts/run-ruff.sh`,
never a bare `ruff` on `PATH`; it runs
the version pinned in `.github/requirements-ci.txt`.

## Time-to-green

The standing target is a p50 under 5 minutes and a p95 under 12 minutes per
pull-request head SHA, measured to the first successful full run of the
required workflow (`ci-status`). This
repository owns the target, tracked on #3932.

## Authoritative references

- [Reuse workflows and pin a commit SHA](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows)
- [Reusable workflow runner and permission behavior](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations)
- [`merge_group` and required checks](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#merge_group)
- [Dependabot configuration options](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference)
