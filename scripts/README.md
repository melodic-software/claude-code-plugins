# Repository scripts

`scripts/` holds this repository's CI checks, sync scripts, and catalog generators, with their tests
beside them. This page covers running them before you push.

- [Set up a clone](#set-up-a-clone)
- [Validate a change](#validate-a-change)
- [Per-suite time budget in CI](#per-suite-time-budget-in-ci)
- [Local pre-flight for hygiene gates](#local-pre-flight-for-hygiene-gates)
- [The check-script contract](#the-check-script-contract)
- [Artifact retention](#artifact-retention)

## Set up a clone

```shell
bash scripts/setup-env.sh
```

Setup fetches the pinned sources in `shared-files.json` and links the shell helpers in `lib/`.
For just that step, run `sh scripts/prepare-shared-files.sh` with Git and Node 24 or newer.
The first run needs access to standards. Later runs reuse the ignored `.shared-files/` checkout.
To update it, follow the [fetcher instructions](https://github.com/melodic-software/standards/tree/main/components/shared-files).
Edit destinations in `scripts/plugin-bundles.d/` and root helper aliases in `package.json` imports.
Run `npm run test:file -- path/to/test` for a single plugin test. Assembly and published hooks prepare their own inputs.

Setup also installs the test dependencies, and the git hooks when one is missing
([shared hooks: setup on a fresh clone](https://github.com/melodic-software/standards/blob/main/components/lefthook/README.md#setup-on-a-fresh-clone)).

## Validate a change

Run the suites that cover your change, not every `**/*.test.sh`. The shell suites are spawn-bound:
Git Bash on Windows pays roughly 140 ms per process spawn against roughly 3 ms on Linux, so a full
local run takes hours on a Windows host.

```shell
scripts/affected-tests.sh                 # list the suites covering your diff vs origin/main
scripts/affected-tests.sh --run           # ... and run them, sequentially
scripts/affected-tests.sh --explain       # ... and say why each one was selected
scripts/affected-tests.sh path/to/file.sh # explicit paths instead of a diff
scripts/pre-pr-check.sh                   # parallel diff-scoped lint, format, policy-ratchets, and size checks
scripts/check-affected.sh [--tests]       # CI's diff-scoped hygiene gates (+ the suites), run on demand
scripts/check-pr-contract-local.sh --title "..." --body-file <path>  # local PR title/body contract pre-flight
```

`--run` is a Linux gate. On a Windows Git Bash host a standing set of suites
fails for reasons that belong to the host rather than to the tree: text-mode
CRLF translation (a native jq and Git Bash line-ending handling), no
unprivileged symlink right, MSYS drive-letter paths against the POSIX form in
fixture assertions, and a missing `scc`. Its exit code there reports host
capability, not whether your change is good, so Windows is not a supported host
for the full `--run` gate ([#3966](https://github.com/melodic-software/claude-code-plugins/issues/3966)).
Selection itself is host-neutral: on Windows, use the listing forms above to see
what your change affects and run individual suites by hand. CI's Linux lanes are
the gate that decides.

It maps a changed file to its co-located suite, to any suite that names it, and
to its dependents transitively, and it fans a shared-lib change out to every
carrying plugin by reading the `--print-manifest` output of each
`scripts/sync-*.sh` script, the same manifests CI's sync steps enforce. The
fan-out is derived on every run, never transcribed, so a new carrying plugin is
covered the moment it exists.

All four ecosystems that carry suites here are selected, each by its own naming
convention: shell `*.test.sh`, Node `*.test.js` and `*.test.mjs`, Python
`test_*.py`, and Pester `*.Tests.ps1`. Only the shell suites are executed by
`--run`, because the others are driven by lane-specific invocations that cannot
be derived from a suite path; those are named as `NOT RUN` and `--run` exits 3
rather than reporting success over suites that never executed.

A changed file that maps to nothing is an **error**, not an empty selection:
"zero suites" must never be read as "nothing to run". Path classes that
genuinely carry no suite are recorded, with the CI lane that does cover them, in
[`affected-tests-no-suite.txt`](affected-tests-no-suite.txt);
`--allow-unmapped` is the escape hatch for everything else. That list is for
prose and manifests, never for code: a source file with no coverage is supposed
to fail here. A **deletion** is the one exception: a changed path that no longer
exists and that nothing claims is reported as a visible `deleted:` note instead
of the error, because there is no content left to cover. A deletion that a
surviving suite still names (a co-located test left behind, a suite that
references the dead path) keeps selecting those suites, which are exactly what
fails loudly if the deletion broke something.

A suite must declare the files it reads, and only CI checks that: the `Verify Test Scope` job traces
each suite the pull request adds or changes and fails on a read that does not select the suite. To
trace one on Linux, run `scripts/selection-audit.sh trace --strict <suite>`.

`--run` alone is sequential. `--jobs N` runs N shell suites at a time, except
those in [`run-plugin-tests-serial.txt`](run-plugin-tests-serial.txt), which
assert wall-clock ceilings or probe concurrency and still run one at a time.
Selection is what shortens a run. On a pull request, CI runs the suites
[`plan-test-lanes.sh`](plan-test-lanes.sh) selects for the change.

## Per-suite time budget in CI

On GitHub Actions, `scripts/run-plugin-tests.sh` times each shell suite a
`test-bash` leg runs:

| Suite wall time | Result |
|---|---|
| over 120 s | `SLOW:` line and a warning annotation naming the suite; the leg still passes |
| over 300 s | `FAIL:` line and an error annotation; the leg fails |

Basis, from the shell medians in [`suite-seconds.txt`](suite-seconds.txt) (measured on
`ubuntu-24.04` CI runners through 2026-10-28):

- 120 s is the work the planner packs into one `test-bash` leg, so a suite
  over it fills a leg on its own.
- 300 s is a sixth of the `test-bash` job's 30-minute `timeout-minutes` in
  `pr-require-checks.yml`.

A suite that needs more gets a row with its own ceiling in
[`suite-budget-exceptions.txt`](suite-budget-exceptions.txt),
so the exception shows in review. A suite with a median over 150 s, half the
ceiling, starts there at 480 s. Outside CI the check is off, since the numbers are CI
runner times; `PLUGIN_TEST_SUITE_BUDGET=1` turns it on. Python suites in the
`test-python` lane are not budgeted. Every run, in CI or not, prints a
`TIME: <suite> <seconds>s` line after each suite's result, so a leg's log shows
the time each suite took.

## Local pre-flight for hygiene gates

A CI gate's name is not its local command, so several hygiene findings only show up after a push.
Every gate below has a local form.

| CI gate / step id | Local command | Notes |
|---|---|---|
| `plugin-options-docs` | `python3 scripts/sync-plugin-options-docs.py --check` | Regenerates from `plugin.json` `userConfig`. Do not hand-edit the README block. |
| `config-cascade-semantics` | `python3 scripts/sync-config-cascade-semantics.py --check` | Regenerates the glance table from the Implementers rows; run it without `--check` after editing a row. Do not hand-edit the generated block. |
| `gather-block` | `python3 scripts/sync-gather-block.py --check` | Regenerates each skill's gather-block rule text from `BLOCK_TEXT` in `scripts/sync-gather-block.py`; run it without `--check` after editing `BLOCK_TEXT`. Do not hand-edit a generated block. |
| `typos` | `typos --config <standards>/_typos.toml` | As the CI composite runs it: the standards org layer's `_typos.toml` is the `--config`, and typos merges in this repository's root `_typos.toml`. |
| `markdown` | `markdownlint-cli2` | Config: the standards org layer's `.markdownlint-cli2.jsonc`. |
| `purged-em-dashes` | `scripts/check-purged-em-dashes.sh` | In-repo. |
| `changelog-parity` | `scripts/check-changelog-parity.sh --check` | In-repo; add `--check-bump origin/main` for the version-bump check. A bare run exits 2 with a usage message. |
| `shell-portability` | `scripts/check-shell-portability.sh origin/main` | In-repo; `--all` scans the whole tree. A bare run exits 2 with a usage message. |
| `comment-hygiene` | `bash scripts/check-comment-hygiene.sh origin/main <files>` | In-repo wrapper; fetches the patterns of `melodic-software/standards`, and the file types of the `check-comment-markers` action at the `run-checks.yml` ref in `origin/main`'s `.github/workflows/_pr-run-checks.yml`, so it needs network. File paths are relative to the repository root. |
| `vocabulary` | `python3 -I scripts/check-vocabulary.py [<files>]` | In-repo; with no files it scans every tracked file, as the weekly CI run does; on a pull request CI passes the changed files. Senses and allowlists: `scripts/vocabulary-senses.json`. |
| `machine-specific-paths` | `STANDARDS_DIR=<standards> EXTENSIONS='<extensions>' EXCLUDE='<excludes>' bash <ci-workflows-checkout>/.github/actions/check-machine-paths/check-machine-specific-paths.sh` | Run from the repository root. See [Running `machine-specific-paths` locally](#running-machine-specific-paths-locally). `scripts/check-affected.sh` runs the same scan on the changed files without a `ci-workflows` checkout. |
| `policy-ratchets` | `node <standards>/components/policy-ratchets/check-policy-ratchets.mjs --root . --base-ref origin/main --files <paths>` | Zero-dep CLI from cached `standards`; wired automatically into `scripts/pre-pr-check.sh` and `scripts/check-affected.sh`. |
| `PR Check Contract` | `scripts/check-pr-contract-local.sh --title "<title>" --body-file <path>` | Runs cached `pr-convention-policy.mjs`, `check-body-sections.sh --contract`, `ci-squash-header-lines.sh` and `ci-follow-ups-marker.sh`. |

`scripts/check-affected.sh` runs the rows that apply to a diff, `typos`, `machine-specific-paths`, `plugin-options-docs`, `changelog-parity`, `comment-hygiene`, `vocabulary` and `markdown` among them, and prints `CI only: <gate>` for every hygiene gate it leaves to CI, the whole-repo scanners included. Its `machine-specific-paths` check repeats the composite's scan and exemptions over `plugins/guardrails/lib/path-detection/machine-path-patterns.sh`, assembled from the same standards component as the composite, with the `machineSpecificPathsExclude` pathspecs of the branch's `automation.json` that leave out nothing `origin/main` scans. `scripts/check-affected-gates.txt` lists each gate and how it is covered.
`scripts/aggregate-hygiene-results.sh` consumes CI step outcomes; it does not run the gates.

- **Claim:** every row of the mapping table is a local command; `machine-specific-paths` runs the
  composite's own entry script.
- **Basis:** the #3522 owner decision (document running the composite's script from a
  `ci-workflows` checkout). Verified: the script runs standalone and needs only `STANDARDS_DIR`,
  `EXTENSIONS` and `EXCLUDE`.
- **Check:** `scripts/check-affected.test.sh` fetches the composite at the `run-checks.yml` ref in
  `.github/workflows/_pr-run-checks.yml` and fails when its `extensions` default differs from
  what `scripts/check-affected.sh` uses, or when its entry script and `scripts/check-affected.sh`
  disagree on a case.

### Running `machine-specific-paths` locally

The gate is a composite in `melodic-software/ci-workflows`. Its entry script runs standalone from a
`ci-workflows` checkout and reads the patterns from the `melodic-software/standards` checkout that
`STANDARDS_DIR` names.

1. Read the ref from the `run-checks.yml` line of `.github/workflows/_pr-run-checks.yml`, and the
   `:(exclude)...` pathspecs from `checks.runChecks.machineSpecificPathsExclude` in `automation.json`.
2. Fetch `ci-workflows` at that ref and detach at it (works for branches and tags):
   `git -C <ci-workflows-checkout> fetch origin <ref> && git -C <ci-workflows-checkout> switch --detach FETCH_HEAD`
   (or add a worktree at `FETCH_HEAD`).
3. From the repository root, run the row's command with `EXTENSIONS` set to the action's default,
   `*.cs *.csproj *.json *.jsonc *.js *.jsx *.md *.props *.ps1 *.psm1 *.py *.sh *.slnx *.targets *.tmpl *.toml *.ts *.tsx *.yaml *.yml`,
   and `EXCLUDE` set to those pathspecs.

The script uses `git grep` in the current directory: it scans tracked files only, so `git add -N`
or commit a new file before running. Exit 0 is clean, exit 1 means findings.

## The check-script contract

`scripts/check-*.sh` is one family with one caller-visible interface, so a CI
lane, a wrapper, or an agent reads a run's outcome without knowing which member
produced it.

| Exit | Meaning |
|---|---|
| `0` | Clean. The check ran over its whole corpus and found nothing. |
| `1` | Findings. The check ran and something in the tree is wrong. |
| `2` | Environment or usage. The check could not run: a missing tool, a bad argument, a repo root or shared library that did not resolve, a git query that failed. Nothing was inspected, so this is never a pass. |

Findings and diagnostics go to **stderr**; **stdout** carries the clean-run
statement and, for the discovery or list modes some members offer, the report
that mode exists to print.

Exits `1` and `2` stay apart because "your tree is wrong" and "I could not
look" are different answers, and a lane that reads only success or failure
collapses them into one. This is the mechanical form, for this family, of the
fail-loud rule in
[`lib/references/liveness-assertion.md`](../lib/references/liveness-assertion.md).
An environment failure is spelled out rather than left to `set -e`: resolving the
repo root and sourcing a shared library each end in `|| exit 2`, because `set -e`
would exit with the failing command's own status and hand the caller a `1` that
reads as findings.

[`check-script-contract.test.sh`](check-script-contract.test.sh)
holds the contract. Every member is registered there and a new one fails as
unregistered. Each member that declares a prerequisite is run with that
prerequisite taken away and must exit `2` on stderr; each member with a fixture
recipe is also run clean (exit `0`, statement on stdout) and against a seeded
violation (exit `1`, finding on stderr and not on stdout). A member with no
recipe yet is held to those last two halves by its own co-located suite.

Four members diverge on purpose:

- `scripts/check-hook-exec-form.sh` treats a hook declaration it cannot parse as
  a finding (`1`), not an environment problem. The input is what is wrong, and
  clearing a file the gate never read is the silent no-op it exists to catch.
- `scripts/check-killswitch-hoist.sh` stops at `1`, not `2`, when the hook corpus
  scans to empty or the inlined kill-switch predicate no longer agrees with the
  `hook::is_enabled` it duplicates. Both are statements about the tree, not about
  the host.
- `scripts/check-cant-fail-scan.sh <base>` exits `0` with a `Not applicable`
  line counting the changed files when none of them is a test file: its corpus
  is the changed test files, and a change that adds no test cannot add one that
  cannot fail. An empty diff while HEAD is not the base exits `2`, since it
  checked nothing, as `scripts/check-affected.sh` does.
- `scripts/check-skill-links.sh` exits `0` with findings: the owner made it report-only. It lists
  each skill whose `## Next` or `## Related` targets differ from its row in
  [`skill-links.json`](skill-links.json), skills with no row, and optional-plugin mentions
  without "(if enabled)". `2` still means it could not run.

The contract governs the observable interface, not the option set: `set -euo`
and `set -uo` both appear in the family and neither is required, which is why
the prologue states its own `|| exit 2` instead of depending on which one is in
force. Members still resolving the repo root under `set -e` alone are aligned on
touch.

## Artifact retention

[`check-artifact-retention.sh`](check-artifact-retention.sh) holds every
`actions/upload-artifact@` step in `.github/workflows/*.yml`/`*.yaml` and
every `action.yml`/`action.yaml` under `.github/actions/` to the days
[`.github/artifact-retention.json`](../.github/artifact-retention.json) names for
the artifact's family. An upload with no `retention-days` keeps its artifact for
the repository default, 90 days, and every kept artifact lengthens the listing the
pr-verify evidence reader pages through, so each row names who reads the family
and why its length is needed.

A step's family comes from its `with.name`, first rule that applies:

1. A name with no `${{` is static and matches the family whose key equals it. A
   `*` family never takes a static name.
2. A name with `${{` after literal text matches the family whose key is that text
   followed by `*`, exactly: `patch-${{ inputs.lane }}-...` matches `patch-*`, so
   `verdict-*` never takes `dependency-verdict-...`.
3. A name starting with `${{` matches the family whose `uploads` list holds
   `<file>#<job id>` for the step's job; in a composite action the job id is
   `runs`.

A finding is a step with no name, a name matching no family or two, no
`retention-days`, a value that is not a whole number of days, or a value other
than its family's. `max` is 90 days. A row naming `computed-by` (a script that
must exist) lets its steps read `${{ steps.<id>.outputs.retention-days }}`; its
value records the longest that script returns.

A row's `scan` says whether its uploads are lane or eval artifacts
`lib/publish-gate.mjs` `scanLeak` clears first. `upload`: each upload follows a
`melodic-software/ci-workflows/.github/actions/scan-upload@main` step over the
same path and its `if:` requires that step's clean output, or it reads from
the read runner's leak-scan output directory and requires leak-scan's clean
output. `plaintext`: an earlier scan step in the same steps clears the plaintext
the upload seals. `none`: no scan. A scanned upload without that step is a
finding.

The table must pass `.github/artifact-retention.schema.json`; each reader and
`max-reader` must start with a path that exists; a `max` row names a
`max-reader` that is one of its readers; each `uploads` entry names a job that
uploads a computed name; and every family matches at least one step, so a
removed upload leaves no row behind.
