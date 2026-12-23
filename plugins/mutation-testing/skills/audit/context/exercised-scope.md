# mutation-testing audit: the exercised scope, record and replay

## The exercised scope (`--exercised`)

The diff scope asks whether the suite checks the changed code. `--exercised` asks whether the
changed tests check the code they call. Each mutant runs against those tests only, so a strong
existing test cannot kill it and hide a weak new one, and the verdict is for the tests as one set:
a mutant is killed when any test in the set fails. Each paragraph below replaces the named step of
the diff scope for this run only.

**The test set.** The changed files are the committed range, `git diff --name-only
<diff-target>...HEAD`, plus the working tree, `git status --porcelain --untracked-files=all`
(tracked modified files and untracked files, each listed by path), so tests an agent has just
written count before they are committed. A scope path narrows them. With `--exercised <test-path>`
the files under that test file or folder replace the changed files, the mapping starts from them,
and every step below that reads "the test set" means the tests under that path. That is not the scope path, which only narrows the changed files.

**Which files are tests.** For each candidate file, invoke `/testing:audit --file <path>` (if enabled) through
the Skill tool and read the `adapter:` line of its coverage block:

- `adapter: <id>`: a test, in the set.
- `adapter: none (no adapter claims this file)`: not a test.
- `adapter: none (<id> claims this file and is off in the testing config)`: not in the set. The
  report lists it as skipped with that reason, because the team turned that adapter off.

When the `testing` plugin is not enabled, refuse: `--exercised` needs the `testing` plugin to
recognize test files. Never guess from file names. A set with no tests ends the run as `no changed
tests: scope empty`, a result, never a clean run.

**The mapping.** Read each test in the set and list the functions it calls directly that are defined
in files inside the `mutate` globs. The mapped-line set is the bodies of those functions. Only direct
calls from the test body count, not callees of callees, so a call through dependency injection, an
interface, HTTP or a test helper maps nothing. The scope report lists the mapped functions. Zero
functions ends the run as `no mapping: scope empty`, a result, never a clean run. The mapped-line
set is the scope `--exercised` resolves to, so a mode that takes `--paths` can take `--exercised`
or `--exercised <test-path>` instead and inherit these limits; `--record-mutants` records over it.

**Runner and regime.** Use the configured tool's own test restriction only where
[`context/tool-test-restriction.md`](tool-test-restriction.md) reads `yes` in its
no-coverage column, with that row's option and source cited in the scope report. Otherwise run the
manual protocol ([Phase 2](../SKILL.md#phase-2-generate)) with the config's `test-command`, replacing the
`{tests}` word with the test paths, each wrapped in single quotes with every `'` inside it written
as `'\''`, so no character in a file name reaches the shell unquoted. When `test-command` starts with `dotnet test`, run `bash "<plugin-root>/scripts/dotnet-test-selection.sh" <test path>...` <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
over the test set instead, as [`context/tool-test-restriction.md`](tool-test-restriction.md) "Running a .NET test set" says. No `test-command`, one where `{tests}` is not a standalone unquoted word, or another <!-- portability-ok: R6 kept-adapter operation - dotnet-test-selection.sh -->
runner that only filters by name: refuse, naming `/mutation-testing:setup apply`. This is decided in Phase 0 and never switched mid-run.

**Phase 0, in this order:** config; tool availability; the no-test-command stop (SKILL.md
[Phase 0](../SKILL.md#phase-0-preflight)); the test set; which files are tests; the
mapping; runner and regime; the dirty-target stop, on the mapped files; the regime gate with its
refusal rule; one baseline run of the test set alone, which replaces the full-suite baseline (red
stops the run); then the Phase 0 snapshot. A red test outside the set cannot kill these mutants, so
it does not stop the run.

**Phase 1.** Steps 2 and 3 key on the mapped-line set instead of the changed lines, so an arid
record on a mapped node still applies. Step 4's selection is the test set, not every covering test.
The effort cap, `--max` and `max-mutants` apply unchanged, and step 5 times the test set.

**Phase 3.** Each mutant runs against the whole test set. There is no rerun after the loop; the
flaky-test gotcha in SKILL.md "Gotchas" states that limit.

**Phase 4.** The brief hands over the whole test set for every survivor, not only the tests that
reached it.

**Phase 5.** The report carries the scope line, coverage and gap labeled with the same tests, and
the blind-spot line ([`templates/report.md`](../templates/report.md)). Coverage and gap come from the
tool's no-coverage state only where the restriction keeps it; under the manual protocol both print
`unknown` and files are listed in path order, never ranked on an assumed coverage. The blind spot
is the one stated in the `principles` skill's
[`theory.md`](../../principles/reference/theory.md) "What a mutation score is evidence for": a test
that copies the production formula kills the same mutants as one that states a literal, so a clean
run does not clear a restated or copied expected value. That check belongs to the `testing`
plugin's task-end judge rule `testing/judge/rule-restated-expectation`.

## Record and replay

`--record-mutants <file>` writes the mutants an exercised run applied, with their states.
`--replay-mutants <before> --record-mutants <after>` applies exactly those mutants again after the
tests changed and compares the records with `bash "<plugin-root>/scripts/compare-records.sh" <before> <after>`:
every mutant detected before must still be detected. Read [`context/mutant-record.md`](mutant-record.md)
before either run: it owns the record format, the refusals, the replay's Phase 0, and the `Gate:` lines.
