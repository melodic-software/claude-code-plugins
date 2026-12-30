# Repository scripts

`scripts/` holds this repository's CI checks, sync scripts, and catalog generators, with their tests
beside them.

- [Set up a clone](#set-up-a-clone)
- [Validate a change](#validate-a-change)
- [Per-suite time budget in CI](#per-suite-time-budget-in-ci)
- [Local pre-flight for hygiene gates](#local-pre-flight-for-hygiene-gates)
- [The check-script contract](#the-check-script-contract)
- [Artifact retention](#artifact-retention)

## Set up a clone

Run `bash scripts/setup-env.sh` to fetch pinned sources in `shared-files.json`, install test
dependencies, and wire missing git hooks
([shared hooks: setup on a fresh clone](https://github.com/melodic-software/standards/blob/main/components/lefthook/README.md#setup-on-a-fresh-clone)).
To fetch shared files alone, run `sh scripts/prepare-shared-files.sh` (requires Git, Node 24+, and
initial access to `standards`; subsequent runs reuse the ignored `.shared-files/` checkout). Run a
single plugin test with `npm run test:file -- path/to/test`.

## Validate a change

Run the suites covering your change rather than all `**/*.test.sh` (Git Bash on Windows pays ~140 ms
per process spawn vs ~3 ms on Linux, so full runs take hours on Windows):

- `scripts/affected-tests.sh --help` documents selection rules, flags (`--run`, `--explain`,
  `--jobs`, `--allow-unmapped`), and exit codes; non-suite path classes live in
  [`affected-tests-no-suite.txt`](affected-tests-no-suite.txt) and serial suites in
  [`run-plugin-tests-serial.txt`](run-plugin-tests-serial.txt).
- `scripts/pre-pr-check.sh`, `scripts/check-affected.sh`, and `scripts/check-pr-contract-local.sh`
  provide local pre-flight for CI lint, hygiene, and PR-contract gates.
- `scripts/selection-audit.sh trace --strict <suite>` reproduces CI's `Verify Test Scope` check on
  Linux.

`affected-tests.sh --run` is a Linux gate. On Windows Git Bash, standing host-level failures (CRLF
translation, unprivileged symlink restrictions, MSYS drive-letter paths, missing `scc`) make `--run`
report host capability rather than tree health ([#3966](https://github.com/melodic-software/claude-code-plugins/issues/3966)).
On Windows, list suites locally and rely on CI's Linux lanes.

## Per-suite time budget in CI

`scripts/run-plugin-tests.sh` enforces per-suite CI wall-time thresholds (enable locally with
`PLUGIN_TEST_SUITE_BUDGET=1`; exceptions live in
[`suite-budget-exceptions.txt`](suite-budget-exceptions.txt)). Python suites in `test-python` are
not budgeted.

Threshold basis from [`suite-seconds.txt`](suite-seconds.txt) (`ubuntu-24.04` runners through
2026-10-28):

- 120 s warning: matches one `test-bash` leg's pack budget, so a suite above it fills a leg alone.
- 300 s failure: one sixth of the `test-bash` job's 30-minute timeout in `pr-require-checks.yml`.
- 480 s exception start: assigned to suites whose median exceeds 150 s (half the ceiling).

## Local pre-flight for hygiene gates

[`scripts/check-affected-gates.txt`](check-affected-gates.txt) names each CI hygiene gate's local
`scripts/check-affected.sh` runner check, or for CI-only gates its source and, where one exists,
its command. Local linter commands live under `conventions.ecosystems` in
[`automation.json`](../automation.json). Regenerate synced documentation blocks through their
`scripts/sync-*.py` scripts rather than hand-editing them.

### Running `machine-specific-paths` locally

The composite lives in `melodic-software/ci-workflows` and requires `gitleaks` on `PATH` plus a
`melodic-software/standards` checkout in `STANDARDS_DIR`:

1. Read the ref from the `run-checks.yml` line of `.github/workflows/_pr-run-checks.yml` and the
   pathspecs from `checks.runChecks.machineSpecificPathsExclude` in `automation.json`.
2. Detach a `ci-workflows` checkout at that ref (`git -C <checkout> fetch origin <ref> && git -C <checkout> switch --detach FETCH_HEAD`).
3. From the repository root (with new files staged via `git add -N`), run:
   `STANDARDS_DIR=<standards> EXCLUDE='<excludes>' bash <ci-workflows-checkout>/.github/actions/check-machine-paths/check-machine-specific-paths.sh`.

## The check-script contract

`scripts/check-*.sh` shares one exit-code interface (`0` clean on stdout, `1` findings on stderr,
`2` environment/usage error on stderr), enforced by
[`check-script-contract.test.sh`](check-script-contract.test.sh).

Exits `1` and `2` stay separate so callers never collapse "tree is wrong" and "could not inspect"
([`lib/references/liveness-assertion.md`](../lib/references/liveness-assertion.md)). Environment
failures use explicit `|| exit 2` rather than `set -e` alone, because `set -e` would pass a `1`
that reads as findings.

Intentional divergences:

- `scripts/check-hook-exec-form.sh` exits `1` on an unparsable hook declaration (the tree input is
  broken, preventing silent no-ops).
- `scripts/check-killswitch-hoist.sh` exits `1` when the hook corpus scans empty or the inlined
  predicate drifts from `hook::is_enabled` (both are tree defects).
- `scripts/check-cant-fail-scan.sh` exits `0` (`Not applicable`) when no test file changed; an empty
  diff while HEAD differs from base still exits `2`.
- `scripts/check-skill-links.sh` exits `0` with findings (owner made it report-only; `2` still
  signals environment/usage errors).

## Artifact retention

[`check-artifact-retention.sh`](check-artifact-retention.sh) (implemented in
[`check-artifact-retention.mjs`](check-artifact-retention.mjs)) enforces
[`.github/artifact-retention.json`](../.github/artifact-retention.json) (validated by
[`.github/artifact-retention.schema.json`](../.github/artifact-retention.schema.json)) across all
`actions/upload-artifact@` steps.

Keep retention as short as readers require: an upload omitting `retention-days` defaults to 90 days,
and every retained artifact slows the pr-verify evidence reader's listing pagination.

A step's family comes from its `with.name`, first rule that applies:

1. A name with no `${{` is static and matches the family whose key equals it. A `*` family never
   takes a static name.
2. A name with `${{` after literal text matches the family whose key is that text followed by `*`,
   exactly: `patch-${{ inputs.lane }}-...` matches `patch-*`, so `verdict-*` never takes
   `dependency-verdict-...`.
3. A name starting with `${{` matches the family whose `uploads` list holds `<file>#<job id>` for
   the step's job; in a composite action the job id is `runs`.
