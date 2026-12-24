<!-- portability-scope: ecosystem=dotnet - R6 kept-adapter runner examples in YAML template -->

# Mutation testing configuration

`/mutation-testing:setup apply` writes the YAML block below, without the Markdown around it, as
the team layer `docs/conventions/mutation-testing.yaml`, validated by the plugin's
`schemas/mutation-testing.schema.json`. `/mutation-testing:audit` reads it, and falls back to
`tool: manual` and asks for the test command when no layer exists.

Layers resolve the user layer (the plugin's `userConfig`, which carries only `operators` and
`max_mutants`) → team (`docs/conventions/mutation-testing.yaml`) → personal override
(`docs/conventions/mutation-testing.local.yaml`, gitignored). Scalars override; lists union. The
team file is team-shared and must be committed.

Arid-node suppressions live in a separate file, `.claude/mutation-testing-arid.md`,
so that a config diff reads as a policy change and a suppression diff reads as an
accepted finding.

```yaml
# Team layer for the mutation-testing plugin. Schema: the plugin's
# schemas/mutation-testing.schema.json; keys: its skills/setup/templates/config-template.md.

# The mutation tool driving this project's test runner. Any id is accepted.
# Shipped adapters: stryker-js | stryker-net | stryker4s | pitest | infection | mutmut
# Any other id (cargo-mutants, say) keeps this file valid, but the audit reports
# it as having no shipped adapter and offers `manual` instead of running it.
# `manual` is reserved: no off-the-shelf tool covers this language, and the audit
# applies each mutant by the single-operator manual protocol in the principles skill.
tool: <tool-id>

# How to invoke it. Left explicit rather than derived, because every project wraps
# its tooling differently (npm script, dotnet tool, gradle task, make target).
command: <exact command, e.g. "npx stryker run">

# The git ref the diff is taken against. Resolve it from the repository's own
# default branch -- `git symbolic-ref --short refs/remotes/origin/HEAD` -- and
# write the resolved value here. Never hardcode a branch name: this template is
# forge- and ecosystem-agnostic, and a repo whose trunk is not the one you assumed
# would silently scope every run to nothing.
diff-target: <resolved from origin/HEAD>

# Source roots to mutate. Exclude generated code, vendored directories, and test
# code -- mutating tests measures nothing.
mutate:
  - <glob>
  - <glob>

# Operator set. `default` means the tool's own defaults, which is the recommended
# value: optional and experimental operators raise the mutant count and the
# unproductive rate together.
# `narrow` restricts to statement-block removal plus relational-operator
# replacement, for a cheaper run on a slow suite.
operators: default

# Per-mutant timeout in milliseconds, derived from the measured baseline suite
# time recorded by `setup check` -- not guessed.
timeout-ms: <n>

# Measured wall-clock of one unmutated suite run, in milliseconds, at the time
# setup last ran. Recorded so a later slowdown is visible rather than inferred;
# the audit's run estimate times its own build and test run instead.
baseline-suite-ms: <n>

# Optional. Cap on how many mutants a single audit run will generate, as a guard
# against an unexpectedly large diff. Omit for no cap. When a run hits the cap it
# reports what it dropped -- a truncated run must never read as a clean one.
max-mutants: <n>

# Optional. The project's own test command for runs restricted to named test
# files, used by `audit --exercised` under the manual protocol. `{tests}` must
# be a standalone, unquoted word; it is replaced with the test paths, each
# single-quoted as its own argument, so the runner must take file paths.
# `dotnet test {tests}` is the one name-filter form: the audit runs it once per
# test project, with `{tests}` replaced by that project and a class filter.
# Other runners that only filter by name cannot use it.
test-command: <command containing {tests}>

# Optional. How much independent checking the audit runs: off | light | standard
# | strict, default light. light and off skip the Phase 4 classification
# subagent and report every survivor that shows a gap as productive, marked
# unverified, and the rest unclassified. Read from the default branch
# only, so a branch cannot lower it; verification_skills.audit beats it. Levels:
# docs/contracts/verification-level/README.md in the marketplace repository.
verification: light
```

**A red suite gives no baseline time.** Leave `timeout-ms` and `baseline-suite-ms` out of the file,
and say in the reply that no timeout could be derived and that this setup must be run again once the
suite is green.

There is no key listing test files. `audit --exercised` asks the `testing` plugin's scanner which
changed files are tests, so the pattern list stays the one that plugin owns.

## What the reply says

After `/mutation-testing:setup apply` writes this file, say in the reply each of these that holds,
even when no question was asked about it:

- **Default operators**: why. Optional and experimental operators raise the mutant count and the
  unproductive rate together.
- **Personal overrides**: they go in `docs/conventions/mutation-testing.local.yaml`.
- **Red suite**: it kills every mutant, so an audit now would report a false perfect score.
- **Name-filter-only runner**: a separate INFO row in the check table, "filters by name only, so no
  `audit --exercised`", and that `/testing:cleanup` (if enabled) offers only its cannot-fail-only mode.
- **Score gate asked for**: none was written, in the config or outside it. What to use instead: the
  covered-code score, the files ranked by oracle gap, and the survivors handed to `/testing:write`
  (if enabled), all from `/mutation-testing:audit`.
- **Commit**: a request to take the recommended answers is not acceptance of a commit. Give the
  commands, and keep a retired .claude/mutation-testing.md out of them until that commit exists.

## Deliberately absent

**There is no score-threshold field.** A mutation score has a permanent, unknowable ceiling below
100% because equivalent mutants cannot all be removed, and every point of score is purchasable by
suppressing a mutant, so a gate selects for suppression over testing. Report the number; do not gate
on it. The reasoning, with sources, is in the `principles` skill's `scaling-and-suppression.md`.

To a user who asks for a gate, offer what `/mutation-testing:audit` does instead: it reports the
covered-code score, ranks files by oracle gap, and hands survivors to `/testing:write` (if enabled).

## Notes for the reader of a diff

- A change to `mutate` changes what is measured. Review it like a coverage-configuration change.
- A change to `operators` changes the denominator of every score. Scores before and after are not
  comparable.
- A change to `diff-target` can silently scope a run to nothing. Confirm it resolves.
