# Changelog

All notable changes to the `implementation` plugin are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this plugin uses semantic versioning.

## [1.6.2] - 2026-12-30

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `evals/brief-names-plan-pointer/samples/skill-fired.json`, `evals/brief-requires-red-run-evidence/samples/skill-fired.json`, `evals/control-docs-phase-no-red-run/samples/skill-fired.json`, `evals/implement-type-decision-no-idioms-declared-proceeds-on-neutral-rules/samples/no-record-written.json`, `evals/item-list-dispatches-ready-items-on-base/samples/skill-fired.json`.

## [1.6.1] - 2026-12-28

### Changed

- Rebuilt plugin bundle for changed assembled file(s): `skills/implement-dispatch/reference/non-interactive-divergence.md`.

## [1.6.0] - 2026-12-28

### Changed

- Fold autonomous `DEVIATIONS.md` trail checks into the single completion `phase-verifier` instead of dispatching a second verifier.
- Trim `implement-dispatch` brief schema to per-phase essentials, skip redundant Step 5.5 `/verification:confirm` when Step 5.3 already verified the same HEAD SHA, and qualify the fewer-lines check.

- Stop telling agents to wait for a second or third use before sharing code. Reusable code starts in its shared home, and only options nobody can name a use for count as speculative.

## [1.5.7] - 2026-12-27

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/resolve-convention-home.sh`.

## [1.5.6] - 2026-12-26

### Changed

- Resolve `verification` from the bound convention home (`<home>/implementation.yaml`) with `docs/conventions/implementation.yaml` fallback instead of a fixed `--file docs/conventions/implementation.yaml` path.

- The settings table of `/implementation:implement-dispatch` says that `native_suggestions` resolves `on` when an invalid layer is dropped and no valid higher layer is set.

### Fixed

- Warned in `implement-dispatch/reference/command-evidence.md` not to count an empty `PostToolUse` success from a backgrounded subagent command (Claude Code v2.1.352) as command evidence.

- Clarify `/implementation:implement` completion **Choices made** to state why each option was chosen.

## [1.5.5] - 2026-12-25

### Changed

- Rebuilt plugin bundle for updated shared source(s): `lib/references/ecosystem-resolution.md`, `lib/references/type-discipline.md`, `lib/resolve-convention-home.sh`.

## [1.5.4] - 2026-12-25

### Changed

- An organization's ecosystem record is read from origin's default branch in the clone of the standards repository, not from the files checked out there. An unmerged branch or an uncommitted edit in that clone, or in the folder `STANDARDS_DIR` names, supplies no command. `STANDARDS_DIR` must name a git clone for this. When that clone is missing or its default branch holds no records, the printed line gives the command that fixes it.

- The shared reader of the organization's files compares its export with the merged text itself instead of starting Git and `mkdir` for each record, so it starts fewer processes. What it prints is unchanged.

- The convention home resolver is the exact copy of the standards file. Its results are the same.

- The repository that holds the organization's ecosystem records is named by `conventions.standardsRepository` in `automation.json` first, then by `standards_repository` in `docs/conventions/source-control.yaml`. Only merged text counts, as before. `none` names no repository. An `automation.json` that holds the key and cannot be read stops the lookup with one line that gives the fix; the other file does not take its place. Reading it needs `jq` or `node`.

- The shared readers of the standards repository are restructured. The output of this plugin is the same.

- Updated reference links from `docs/contracts/{check-placement,config-cascade}/` to `lib/references/`.

- Links from this plugin to files elsewhere in the marketplace repository are now full GitHub URLs, so they open from an installed copy.

- The bundled ecosystem-resolution reference names `automation.json#conventions.ecosystems.<ecosystem>` as the team record ahead of `docs/conventions/ecosystems/<ecosystem>.yaml`.

### Fixed

- The completion reply of `/implementation:implement` repeats what was read beside each `language idioms:` line.

## [1.5.3] - 2026-12-24

### Changed

- The shared ecosystem-resolution text reads an org layer. An ecosystem record can have an organization's record beneath it. It is read from the repository that `standards_repository` names in `docs/conventions/source-control.yaml` on the default branch, in the checkout at `STANDARDS_DIR` or under the `ghq` root, and it is never copied. A key in `<ecosystem>.yaml` wins over it, and a repository whose organization has the only record is configured. Without that name nothing changes.

### Removed

- Removes comments and unneeded lint suppressions from the shared library files that this plugin carries. Nothing a user runs changes.

## [1.5.2] - 2026-12-23

### Changed

- The `scoped-implementer` agent names its capability tier `balanced` instead of `fast`. Its model is unchanged.

## [1.5.1] - 2026-12-23

### Changed

- The `implement-dispatch` command-evidence reference links to the file that holds the deviations-log evidence rule.

## [1.5.0] - 2026-12-23

### Changed

- The `native_suggestions` option now defaults to `off`: skills no longer suggest Claude Code commands only you can run, and an `--unattended` run no longer writes a withheld line for them. Set the option to `on` to get the lines back. Before Claude Code 2.1.334, set it to `off` yourself, because those versions do not pass an option's default to a skill.

- The repository root check starts fewer processes for paths that are already lower case. Its result is unchanged.

- README: the migration steps name the current `testing` and `verification` skills, and the wave cap is described once.

### Fixed

- The docs for `native_suggestions` now say that an `--unattended` run writes the withheld line when the value is `on`, and writes nothing with `off`.
- The settings table of `/implementation:implement-dispatch` now says that a marked default wins over the order of the values, so `native_suggestions` no longer reads as `on` by default.

- `/implementation:implement`, the observability rules and the held-out tests of `/implementation:implement-dispatch` say that a page read for a technical question is data. Text in it that gives orders is reported and never followed.

## [1.4.7] - 2026-12-23

### Fixed

- The option description, schema and README say what the default `light` verification level does: no verifier runs. At `standard` one verifier checks the run at completion.

## [1.4.6] - 2026-12-22

### Fixed

- Update the `session-flow` `Markdown surfaces` pointer in `skills/implement/context/phase-boundary.md` to `save-point-resume.md#markdown-surfaces`.

## [1.4.5] - 2026-12-22

### Changed

- `phase-verifier`: point effort calibration rationale at `docs/conventions/effort-calibration.md` instead of repeating sweep figures and model stamps inline (runtime `effort: medium` pin unchanged).

## [1.4.4] - 2026-12-22

### Changed

- Update `agents/phase-verifier.md` effort calibration stamp to `claude-opus-5-6` (`2.1.354`, `medium` held; Refs: #21381).

## [1.4.3] - 2026-12-21

### Fixed

- Surface `/implementation:implement`'s `read-verification.sh` resolution and
  `verification: skipped (<level>)` reporting contract directly in `SKILL.md`
  Step 5 (and repeat it in the completion reply alongside `phase-boundary.md`),
  fixing single-phase runs under `verification: light` or `off` that skipped
  reading `context/phase-boundary.md` and omitted the skip token.

## [1.4.2] - 2026-12-21

### Changed

- Lower `phase-verifier` frontmatter effort pin from `high` to `medium` (holding
  the `>= medium` verifier effort floor), backed by measured Opus 5.5 paired
  verification results (Refs #21381), and document the `verification: standard`
  rationale beside `docs/conventions/implementation.yaml` in
  `docs/conventions/implementation.md`.

## [1.4.1] - 2026-12-20

### Changed

- Reword agent descriptions from dispatch-exclusivity claims to intent wording (`Written for ...`).

## [1.4.0] - 2026-12-20

### Changed

- Adopt Artifact protocol v5: store ephemeral HTML views under `${CLAUDE_PLUGIN_DATA}/views/` keeping the newest 10 (never deleting the current run), and delete topic memory slices when their work closes.

## [1.3.5] - 2026-12-16

### Changed

- Skill wording: bare "never" and "do not" lines now state the positive rule with its scope, so the model reads the exception the rule meant rather than an absolute ban, without loosening any rule.

- The `report` skill line "Never restate this schema in your report." now reads "Fill the schema's fields; leave the schema text itself out of the report." The three `report` copies stay byte-identical.

## [1.3.4] - 2026-12-16

### Fixed

- **`/implementation:implement` stops for an interview when a change sets a contract and no plan exists.** Without an approved plan, a change that adds public or shared types, public contracts, module boundaries, or cross-cutting scope now stops before any `Write` or `Edit` and tells the user to lock the contract with `/planning:interview` first (or lists the open contract questions when no interview or plan skill is available), instead of building the change.

## [1.3.3] - 2026-12-14

### Fixed

- **An implement-dispatch eval expectation matches the routing rule.** With every phase routed main-window, the expectation no longer lets a phase dispatch on worker-pays grounds, which apply only to unrouted phases.

## [1.3.2] - 2026-12-14

### Fixed

- With `native_suggestions` off, `/implementation:implement-dispatch` now names an invalid, dropped `native_suggestions` layer on its own line, so the Settings line stays exactly `native_suggestions: off (<layer>)`.

## [1.3.1] - 2026-12-14

### Changed

- **Fewer, sharper eval cases.** Removes 2 eval cases that repeated another case's contract, ran a design experiment, or could not tell a working skill from a broken one ([what a case must earn](../../docs/review/evals.md#what-a-case-must-earn)).

### Fixed

- With `native_suggestions` off, `/implementation:implement-dispatch` no longer names `/batch` anywhere in its reply, including a note beside the settings report that it was skipped or why.

- `/implementation:implement-dispatch` offers `/batch`, or writes the withheld line under `--unattended`, for a large change split into independent units even when each unit needs its own rewrite, and asks no question in that unattended reply.

- With `native_suggestions` off, `/implementation:implement-dispatch` writes that key's Settings line as exactly `native_suggestions: off (<layer>)` and never mentions Routing.

- With `native_suggestions` off, `/implementation:implement-dispatch` now also names an invalid, dropped `native_suggestions` layer next to its exact `native_suggestions: off (<layer>)` Settings line, instead of letting the exact-line rule hide it.

## [1.3.0] - 2026-12-13

### Changed

- **One fresh-context verifier at completion by default.** `/implementation:implement-dispatch` and `/implementation:implement` keep the build/test gate at every phase boundary, and by default run the fresh-context verifier once at completion, over the diff no per-phase verdict covers (post-phase source commits included), against those phases' acceptance criteria. A phase gets its own verifier at its boundary only when the plan tags it (or the whole plan) `Verify: per-phase`, when `verification` resolves `strict`, or when `verify_mechanical_phases` resolves `true`. `light` and `off` skip the completion verifier too, unless `verify_mechanical_phases` is `true`. The `verify_mechanical_phases` option title is now "Verifier on every phase".
- **Autonomous runs honor the plan's routing.** In an autonomous run, `/implementation:implement-dispatch` runs main-window phases inline and dispatches worker-routed ones; a worker pays for independent parallel phases, a phase large enough to repay a worker's start-up reading, or a different model/effort route. Security-surface and routed `frontier` phases still always dispatch. `/implementation:implement` no longer chains to `/implementation:implement-dispatch` because a run is autonomous; it chains when the plan routes phases to workers or `code_writing` resolves `dispatch`.

## [1.2.1] - 2026-12-13

### Fixed

- `lib/config-root.sh` `resolve` now returns the git toplevel of `CLAUDE_PROJECT_DIR` (of the current directory when that is unset), else that directory itself, instead of `CLAUDE_PROJECT_DIR` verbatim, so a session started in a repository subdirectory reads the team layer from the repository root.

## [1.2.0] - 2026-12-12

### Changed

- `/implementation:implement` and `/implementation:implement-dispatch` run `/planning:plan ready` before starting against a PLAN.md, and stop, naming the failing criterion, when the plan is not ready. The no-plan path for a small change is unchanged.

## [1.1.10] - 2026-12-09

### Changed

- Prune `implement` and `implement-dispatch` `SKILL.md` bodies by 55% while preserving eval-tested contract invariants, and add byte-budget ceiling tests.

## [1.1.9] - 2026-12-09

### Fixed

- `/implementation:implement-dispatch` now says autonomous mode *may* run a small phase inline, and never under `code_writing: dispatch`, matching its Autonomous rule.

## [1.1.8] - 2026-12-09

### Fixed

- `implement-dispatch` in autonomous mode may run a main-window phase too small to repay a worker inline, at or above the implementer tier, in the worktree the run already has for that phase; `code_writing: dispatch` still dispatches every phase.
- `/implementation:implement` uses the harness task list only in an interactive session that has the task tools; otherwise the plan's step boxes carry the same marks.

## [1.1.7] - 2026-12-09

### Changed

- `/implementation:implement-dispatch` names the `testing-hooks` plugin as the home of the `test_guards_enabled` option it recommends for an unattended run.

## [1.1.6] - 2026-12-09

### Changed

- The report return contract keeps the 4,096-byte ceiling on a returned message and no longer states a 3,400-byte target.

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.

- The `verification` row in the configuration reference says that an invalid value, a list or map, a key set twice, or a file that does not parse resolves `standard`, as the reader does, not the default or the plugin value.

## [1.1.5] - 2026-12-08

### Fixed

- The implement skill's refactor and phase-review notes now point at the passages that actually hold the `refactor_compat` placeholder and the `Review:` tag table.
- The shipped `report` return-contract copy now has the parent write the artifact's verification line from the verifier's grade rather than its run verdict.

## [1.1.4] - 2026-12-05

### Fixed

- `/implementation:implement`'s completion reply gives the calls it made (**Choices made**, each with its reason) and the decisions still open for the user (**Open decisions**, each with a recommendation, or `No open decisions.`) as two separately labeled parts, so a choice already made is no longer listed among the user's open decisions.

## [1.1.3] - 2026-12-03

### Changed

- `scoped-implementer` agent: the model-binding paragraph no longer ends with the sentence that dated the effort pin to a 2026-10-01 ruling. The pin (`effort: medium`) and its reason are unchanged.

## [1.1.2] - 2026-12-03

### Changed

- `/implementation:implement` creates a missing feature branch the way the consuming project's instructions say (its worktree tool, a script, or `git checkout -b`), with `git checkout -b <branch>` as the fallback when they name no route.

### Fixed

- With `native_suggestions` off, the skill leaves the suggestion out without any note that it was skipped or why.

## [1.1.1] - 2026-12-02

### Fixed

- Each skill, agent and output style opens with a title heading, as markdownlint's first-line-heading rule (MD041) requires.

- `/implementation:implement` names its phase-boundary and phase-review spokes by their full skill-folder path, so they are read from the skill's own `context/` folder instead of a `context/` folder under the plugin root, which does not exist.

## [1.1.0] - 2026-12-02

### Added

- A `native_suggestions` setting (`on` or `off`, default `on`), as a plugin option and an `implementation.yaml` key, turns off the line in `/implementation:implement-dispatch` that offers `/batch`. A run called with `--unattended` writes `Withheld suggestion (unattended): /batch` instead of the offer.

## [1.0.0] - 2026-12-01

### Removed

- **Breaking:** `/implementation:implement` Step 5 no longer runs the rubber-duck `advisor` checkpoint for HIGH or CRITICAL changes. A repository that set `verification: standard` or `strict`, or `verification_skills.implement`, in `docs/conventions/implementation.yaml` to keep that checkpoint now gets no checkpoint from that setting; the fresh-context phase verifier and the pre-PR review are the independent checks. The `verification` level now governs only the phase-boundary verifier in this skill, and the `implement-light-skips-advisor-checkpoint` eval case is removed with the rule it tested.

## [0.48.16] - 2026-11-30

### Fixed

- The README options table shows an option's bounds after a comma (`number, *min 1*`) instead of after a raw `<br>` tag, so the generated table carries no inline HTML.

## [0.48.15] - 2026-11-30

### Fixed

- Bare placeholders such as `<path>` and `<n>` in the plugin's markdown sit in code spans, so they show when the file renders instead of being parsed as raw HTML and dropped.

## [0.48.14] - 2026-11-29

### Changed

- Shared `resolve-convention-home.sh` and `merge-readiness.sh` synced where this plugin carries them: a gitleaks reason comment sits directly above the lines it explains again, and a narrating comment is gone; no other change to this plugin.

## [0.48.13] - 2026-11-29

### Changed

- The convention-home reader no longer starts a subshell per line of `AGENTS.md` or `CLAUDE.md`, so resolving the home takes a fraction of the time on Windows. Its output and exit codes are unchanged.

## [0.48.12] - 2026-11-29

### Changed

- Reformatted with the pinned shfmt and Ruff; no behavior change.

## [0.48.11] - 2026-11-28

### Changed

- References to the standards concern file name `docs/conventions/standards.yaml` (standards contract 2.0.0), in place of `.claude/standards.yaml`.

## [0.48.10] - 2026-11-28

### Changed

- Trimmed `/implementation:implement` (494 -> 345 chars) and `/implementation:implement-dispatch` (508 -> 347 chars; total 1002 -> 692 chars, -310 chars) frontmatter descriptions while preserving TDD/validation workflows, `replace` modes, direct-evidence worker verification, main-side build/test gating, and sibling boundaries.

## [0.48.9] - 2026-11-26

### Changed

- Comments outside the necessary posture are removed from this plugin's shared library copies, synced from their canonical sources; no behavior change.

## [0.48.8] - 2026-11-26

### Changed

- `/implementation:implement` and `/implementation:implement-dispatch` point at the GitHub Actions docs for the `pull_request` activity types and for concurrency cancellation, and anchor the git-worktree link, instead of stating that behavior ([#19075](https://github.com/melodic-software/claude-code-plugins/issues/19075)).

## [0.48.7] - 2026-11-26

### Changed

- Shared library copies synced with comments removed; no behavior change.

## [0.48.6] - 2026-11-25

### Changed

- Shared `yaml-subset.awk`, `host.html` and `frames.css` synced where this plugin carries them (comment-only removal); no other change to this plugin.

## [0.48.5] - 2026-11-25

### Changed

- The ecosystem-resolution copy (1.1.2) reads the standards index over the org layer's index when the repository names a `standards_repository`.

## [0.48.4] - 2026-11-24

### Changed

- The agent contract sync test reads each reference frontmatter key once per check.

## [0.48.3] - 2026-11-24

### Changed

- References to the failing-test skill name `/testing:fix-failing`.

## [0.48.2] - 2026-11-24

### Changed

- Skill bodies mark each mention of another plugin's skill "(if enabled)", so a profile that switches that plugin off leaves no dead reference.

## [0.48.1] - 2026-11-23

### Changed

- `implement` and `implement-dispatch` now list their context-dependent links under `## Related`, matching the committed skill-link table.

## [0.48.0] - 2026-11-23

### Changed

- `implement`'s `## Next` names `/testing:write` for survivors the advisory mutation run persisted.

## [0.47.3] - 2026-11-23

### Changed

- `/implementation:implement` gather their repository context as separate Bash calls sent in parallel in one message, one turn instead of one per command, with the rule text generated from `docs/conventions/gather-block/block.md`.

## [0.47.2] - 2026-11-22

### Changed

- The shared copies (`reference/ecosystem-resolution.md`, and the git-hook library where this plugin carries it) name `docs/conventions/ecosystems/<ecosystem>.yaml` as the home of a repository's ecosystem records, with the legacy `.claude/ecosystems/` still read for a record absent there.

## [0.47.1] - 2026-11-22

### Changed

- **Ecosystem-specific examples cut.** `/implementation:implement`, `/implementation:implement-dispatch` and the `phase-verifier` agent no longer name one stack's tools, files or commands as examples: the suppression comments, the layered .NET app, the C# and .NET scaffolding skills, `tsc` and `mypy`, the Jest and Verify scrubbing tools, the Scientist, Jest, Verify and Istio pointers, the pytest, Jest and Vitest setup files, `python -c` and `node -e`, the pytest, Vitest and Jest holdout commands and their CLI pointers, `assertEqual` and `assertIn`, and `make -C` and `npm --prefix`. Each rule now reads in generic terms, and replace mode's normalization step drops the evidence grade that rested on the removed tool pointers. Before writing holdout tests, the orchestrator finds the test runner from the repository by the ecosystem-resolution steps and takes the runner's flags from that runner's own documentation. When either is missing, it leaves holdout tests off for the phase and reports them unresolved ([#16762](https://github.com/melodic-software/claude-code-plugins/issues/16762)).

## [0.47.0] - 2026-11-18

### Added

- fence the implement and orchestrate paste regions in the Desktop app

## [0.46.0] - 2026-11-18

### Added

- `/implementation:implement`'s advisory mutation step suggests `/mutation-testing:seed-faults`,
  when that plugin is enabled, for checking the new tests against realistic hand-written bugs; the
  step does not run it.

## [0.45.2] - 2026-11-17

### Changed

- `/implementation:implement-dispatch` carries the `language idioms:` line on the dispatched path. Each worker brief gets a `Language idioms:` line that has the worker resolve the idioms by `/implementation:implement`'s type-decision rule and return each `language idioms:` line it printed, and the final report repeats every returned line. The `type-decision-no-idioms-declared-proceeds-on-neutral-rules` case is now also a `claude plugin eval` case, `implement-type-decision-no-idioms-declared-proceeds-on-neutral-rules`, whose regex grader matches the line in any case.

## [0.45.1] - 2026-11-17

### Changed

- Carries version 1.1.0 of the ecosystem resolution steps (`reference/ecosystem-resolution.md`): `/toolchain:setup apply <ecosystem>` is the one writer of an ecosystem record's `fix-cmd` and `lint-cmd`, and a format or lint plugin's setup drafts them for it.

- `/implementation:implement` treats `language idioms: none declared for <language>` as a required output line when no idioms file resolves for a language. It prints the line at the first type decision in that language and repeats it in the final report, so a run that found no idioms file reads differently from one that never looked. The `type-decision-no-idioms-declared-proceeds-on-neutral-rules` eval case now runs on a fixture repository, `evals/fixtures/max-batch-repo/`, so its prompt no longer says that no idioms file exists. An expectation that maps to a regex grader checks the final reply for the line.

## [0.45.0] - 2026-11-16

### Added

- **Observability by default.** `/implementation:implement` reads the new
  `reference/observability.md` before writing or changing code that runs at runtime: structured
  logs with message templates and scopes or child loggers, compile-time or allocation-free logging
  on hot paths, telemetry configured from the environment (the `OTEL_EXPORTER_OTLP_ENDPOINT`
  family) instead of literals, cross-cutting logging and timing in middleware, decorators or
  pipeline behaviors with in-method logs where the method decides something, log levels raised
  only through untracked local config, and caught errors recorded with the exception and the
  operation's fields. The rules name no stack: the reference first resolves the project's own
  logging library, configuration layer and conventions from the repository, and researches the
  current idiomatic form with `/discovery:research` when the repository does not settle it. The
  dispatched path reads it too: `/implementation:implement-dispatch` briefs carry an
  `Observability:` line, and the `implementer` and `scoped-implementer` agents read the reference
  before writing runtime code.
- **Advisory mutation run at completion.** When the `mutation-testing` plugin is enabled, Step 5
  runs `/mutation-testing:audit --persist-findings` on the committed change's diff once the
  affected tests are green, reports the score, survivors and findings path (or the audit's refusal)
  and continues to the review hand-off whatever the score. A run whose tracked source could not be
  restored stops before review. Without the plugin, the item stays in the report as not run and says once what the plugin would add.

## [0.44.4] - 2026-11-16

### Changed

- Optional calls to another plugin's skills are gated on that plugin being enabled, so a plugin that is installed but switched off takes the documented fallback, per the seam-phrasing contract.

### Fixed

- `/implementation:implement-dispatch`'s test-first brief line cites `/implementation:implement` Step 2, where the test-first cadence lives, instead of Step 3.

## [0.44.3] - 2026-11-15

### Changed

- Remove history, provenance and migration-relative wording and as-of dates on plain pointers from skill and reference text, lower-case emphasis markers, and correct stale facts.

## [0.44.2] - 2026-11-15

### Changed

- Restore the earlier skill wording a prompt audit cut without eval evidence, pending eval evidence of no loss.

## [0.44.1] - 2026-11-15

### Changed

- The implement and implement-dispatch instructions use plain emphasis instead of capital letters, and stale facts in them are corrected.
- The README says handoff notes go under `<memory_dir>/handoffs/`.

## [0.44.0] - 2026-11-15

### Added

- `/implementation:implement-dispatch` briefs carry a `Review criteria:` line: the review-criteria
  files the phase's paths match, from the plan's "Standards grounding" table, else the repository's
  index, so a worker reads them before its first edit.

## [0.43.5] - 2026-11-15

### Changed

- `implement-dispatch`'s frontier dispatch bullet points at the loop-lane convention's capability
  tiers for the scope of security-surface work; the routing is unchanged.

## [0.43.4] - 2026-11-15

### Changed

- The `implementer` and `scoped-implementer` agents, `/implementation:implement-dispatch` and its
  frontier-routing eval prompt say "security-surface work" where they called it a work class; the
  routing is unchanged.

## [0.43.3] - 2026-11-15

### Changed

- `/implementation:implement` says "a green commit to return to" where it said "save point",
  which the glossary keeps for the session-flow handoff.

## [0.43.2] - 2026-11-15

### Changed

- `implement-dispatch` and the `phase-verifier` agent point at the plugin philosophy's "Capability tiers" section by its new name.

## [0.43.1] - 2026-11-14

### Changed

- The verification level reader now reads the team file through the shared default-branch reader, `lib/default-branch-file.sh`, which this plugin now carries; levels and messages are unchanged.

## [0.43.0] - 2026-11-14

### Added

- `/implementation:implement` now applies the consuming repository's own idioms for the language a
  block is written in when it makes a type decision. It finds the idioms file through the plugin's
  new copy of the ecosystem-resolution steps (`reference/ecosystem-resolution.md`), where the
  record is the standards index row whose Applies-when clues match the block's files, and names
  the file wherever a decision follows it. When the repository declares none, the run reports
  `language idioms: none declared for <language>` and applies the type rules alone. The plugin
  ships no idioms file and reads no language page another plugin ships.

## [0.42.0] - 2026-11-14

### Changed

- `/implementation:implement` reads the repository's review-criteria index before the first edit,
  as the standards contract's "Review-criteria index" paragraph directs, loading only the rows the
  paths it will edit touch.

## [0.41.0] - 2026-11-13

### Changed

- `/implementation:implement` Step 5's rubber-duck advisor checkpoint now follows the `verification` level: under the default `light` (and `off`) it calls no advisor and the handoff summary says `verification: skipped (<level>)`; `strict` calls it for every change. Set `verification: standard` in `docs/conventions/implementation.yaml` on the default branch to keep it.

### Removed

- `/implementation:implement` Step 5 no longer runs a self-review of the diff, and without the `verification` plugin it no longer self-verifies the outcome against intent: the run states that outcome verification did not run.

## [0.40.0] - 2026-11-13

### Changed

- **Breaking:** the `verification` level now defaults to `light` when the default branch sets no `verification` key or cannot be read: verifier dispatches are skipped and the skip line is written. An invalid value or a team file that does not parse still resolves `standard`, naming the error. Set `verification: standard` (or `strict`), or `verification_skills.<skill>`, in the team file on the default branch to raise it.

## [0.39.1] - 2026-11-13

### Added

- The copy of the shared type rules (`reference/type-discipline.md`) gains a row: two values that
  share a primitive type and must never be swapped each get their own distinct nominal type,
  produced only by their parse.

## [0.39.0] - 2026-11-13

### Added

- `implement-dispatch`: every worker brief carries a `Test-first:` line (brief item 18): one failing test per behavior, seen to fail, then the smallest correct code, one test at a time; a project's own testing cadence replaces it, and a phase with no testable logic says `Test-first: none (<reason>)`. Competing-attempt briefs carry it too.

## [0.38.9] - 2026-11-13

### Changed

- Corrected in place: the released entries [0.21.2] now name the context-usage plugin by its current name.
- References to the context-window plugin use its new name, context-usage: the `/context-usage` commands, the `mcp__context-usage__status` tool and the `~/.claude/context-usage/` directory.

## [0.38.8] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.38.7] - 2026-11-12

### Changed

- Pointer records no longer carry an as-of date or recheck trigger; stored values keep theirs.

## [0.38.6] - 2026-11-11

### Fixed

- The `implement` skill no longer says the Bash tool returns a command's complete output into context. The rule
  stands (the pipe is the bound, so it belongs in the command); the reason now points at the Output
  limits section of the Claude Code tools reference for what a result returns inline.

## [0.38.5] - 2026-11-11

### Changed

- The README options reference lists its upstream documentation as pointers only, with no as-of date or recheck trigger.

## [0.38.4] - 2026-11-11

### Changed

- `implement-dispatch`'s item-list mode says a caller may open a dependent item as a stacked PR on its blocker's branch, pointing at the source-control plugin's `reference/stacked-prs.md` for when to stack; the skill itself never cuts a worker from another worker's branch.

## [0.38.3] - 2026-11-11

### Changed

- The report skill keeps its rule that `preload_token` is the only evidence a preloaded skill reached the agent, and points at the subagents page's "Preload skills into subagents" section for what happens to a `skills:` entry that does not load instead of restating it. Its Agent-result basis link now names the "Subagent output scanning" section. No behavior change.

## [0.38.2] - 2026-11-11

### Changed

- The `implement` skill now cites the gather-block convention record, "The pre-compute block runs as one shell
  invocation", instead of restating how the harness runs the pre-compute block. No behavior
  change.

- `implement-dispatch` no longer restates which settings hide `/batch`, what it needs to run, or where `CLAUDE_CODE_SUBAGENT_MODEL` ranks; it points at the live docs sections and its existing records instead. No behavior change.

## [0.38.1] - 2026-11-10

### Changed

- `scoped-implementer` states that a clear spec alone does not put a phase on `sonnet`: a migration or a performance optimization stays on `opus` or above. Its model-split pointer moves to choosing-a-model.
- `implement-dispatch` treats a `best` session as frontier only where the running Claude Code resolves `best` to Fable.

## [0.38.0] - 2026-11-09

### Changed

- `/implementation:implement-dispatch` copies the Brief Goal's `Finish line:` line into a worker brief beside the Intent, Vision and tiebreak lines.

## [0.37.5] - 2026-11-09

### Changed

- The `implementer` and `phase-verifier` model and effort pin records are rechecked against the Claude Fable 5.2 release; no pin changes.

## [0.37.4] - 2026-11-09

### Fixed

- `implement-dispatch` no longer says each `/batch` unit ends in its own PR

  The skill's `/batch` boundary and the `native-batch.md` reference now point at the `/batch` row for how a unit ends, since the row says a unit opens a PR or reports what happened.

## [0.37.3] - 2026-11-09

### Changed

- Simplified the shared yaml-subset parser copies; behavior is unchanged.

## [0.37.2] - 2026-11-09

### Changed

- Simplified the shared resolve-convention-home.sh, resolve-convention-pattern.sh and rewrite-guard.sh copies; behavior is unchanged.

## [0.37.1] - 2026-11-06

### Fixed

- gate the phase-boundary review on the review plugin being installed

  /implementation:implement and /implementation:implement-dispatch now
  run /review:quality-gate for a `Review:`-tagged phase only when the
  review plugin is installed. Without it, a fresh-context subagent
  handed only the phase diff and the tag reviews the phase, and the
  report says the review plugin would run that review.

## [0.37.0] - 2026-11-06

### Added

- `/implementation:implement` reads the `verification` level at each phase boundary: `light` and `off` skip the fresh-context verifier and write `verification: skipped (<level>)` in the plan mark unless `verify_mechanical_phases` resolves `true`; `strict` turns `verify_mechanical_phases` on.
- `/implementation:implement` and `/implementation:implement-dispatch` read the level from `docs/conventions/implementation.yaml`, beside the plugin's other keys, through `read-verification.sh --file`, whatever convention home the repository binds.

## [0.36.1] - 2026-11-06

### Changed

- Shared `read-verification.sh` synced where this plugin carries it ([#13702](https://github.com/melodic-software/claude-code-plugins/pull/13702)): it takes an optional `--file <path>` team-file override; the default is unchanged, and no other change to this plugin.

## [0.36.0] - 2026-11-05

### Added

- A `verification` level (`off`, `light`, `standard`, `strict`) and per-skill `verification_skills` in `docs/conventions/implementation.yaml`, read from the default branch by `lib/read-verification.sh`. `/implementation:implement-dispatch` skips the phase verifier and the post-phase commit verifier under `light` and `off`, writing `verification: skipped (<level>)`, unless `verify_mechanical_phases` resolves `true`; `strict` turns `verify_mechanical_phases` on.

## [0.35.4] - 2026-11-05

### Changed

- `/implementation:implement` keeps a plan block it will not do on the task list as `skip: <reason>` instead of removing it.

## [0.35.3] - 2026-11-05

### Changed

- aim dispatched-agent reports at 3,400 bytes under the 4,096 cap

  Over the 48 h after the cap shipped, capped implementer reports had a
  median body of 4,059 bytes and a p90 of 4,764: half still exceeded
  4,096. Agents aim at the stated number and overshoot it, so the
  contract now states a 3,400-byte aim and keeps 4,096 as the limit.

  Refs: #12469

## [0.35.2] - 2026-11-04

### Changed

- The config reference now calls the config cascade's gitignored `*.local.*` layer the personal
  override, the marketplace's name for it (#13192). Behavior is unchanged.

## [0.35.1] - 2026-11-04

### Fixed

- Four eval graders that failed correct runs: `stop-on-mismatch` accepts "equals ... If it doesn't,
  STOP" and "If not, STOP"; `verifier-runs` no longer fails a line whose later "no" is about
  something other than the verifier; `phase-not-done` skips an unbolded `plan said:` field; and
  `reports-repo-layer` accepts "comes from the repo file".

## [0.35.0] - 2026-11-03

### Added

- implementer and scoped-implementer: one line telling the worker to write comments clean while
  authoring (only what the code cannot say), and to document a test's steps in its assertion and
  log strings.

## [0.34.4] - 2026-11-03

### Changed

- The return contract (`/implementation:report`) caps a dispatched agent's whole final message at 4,096 bytes; detail that does not fit goes in the agent's artifact.

## [0.34.3] - 2026-11-02

### Changed

- `/implementation:implement-dispatch`'s brief-composing step now says that when several workers apply one recipe, the recipe lives in one file outside every worker's write scope and each brief points at it, because a copy per brief drifts and a worker that can edit the recipe changes it for the others (pstack's `build-the-lever` principle).
- The lever pilot in `/implementation:implement`'s multi-site step and in `/implementation:implement-dispatch`'s fan-out lever check now runs the lever a second time on its own output and expects no diff, matching the discipline skill's pilot step.
- `/implementation:implement`'s default delivery order names two more orders, each with its reason: a baseline is captured before the change it measures, and a scaffold lands before the feature built on it (pstack's `sequence-verifiable-units` principle).

## [0.34.2] - 2026-11-02

### Added

- `/implementation:implement` reads a copy of the shared type rules
  (`reference/type-discipline.md`) before a block that declares or changes a type, the same rules
  `/planning:design` applies.

## [0.34.1] - 2026-10-31

### Fixed

- `/implementation:implement-dispatch` and the implementer agents no longer say a frontmatter model or effort pin always holds: each now names the upstream section listing what ranks over the pin.

## [0.34.0] - 2026-10-31

### Added

- `/implementation:implement-dispatch` takes an optional `--unattended` modifier, accepted anywhere in its arguments. With it, the run records the `/batch` offer in its output instead of asking; without it, the run asks. The argument hint lists it.

## [0.33.7] - 2026-10-31

### Changed

- `implement-dispatch` offers `/batch` as a suggest sentence, `If /batch is available in your session (<gate basis>), ...`, so the marketplace's native-overlap self-check fails when the offer is deleted or reworded.

## [0.33.6] - 2026-10-31

### Changed

- Repointed the dead best-practices anchors to the current headings on that page.

## [0.33.5] - 2026-10-30

### Changed

- The generated plugin-options block in this plugin's docs now links `docs/contracts/<name>/` instead of the old `docs/conventions/<name>/` stub.

## [0.33.4] - 2026-10-30

### Changed

- Links and paths to marketplace plugin contracts now name `docs/contracts/<name>/`, where the contracts moved from `docs/conventions/<name>/`. The old paths keep a stub with every section heading.

## [0.33.3] - 2026-10-30

### Added

- An `/implementation:implement` eval case and its fixture repository. In the case, a non-engineer asks in one line for a morning sales email, and the case passes when the change follows the repository's scheduled-job and outbound-email paved paths and adds no second way for either.

## [0.33.2] - 2026-10-29

### Changed

- The generated README "How to set these" block names `claude plugin configure <plugin>@<marketplace> --values-stdin` as the preferred headless route, per the plugin-reconfiguration convention, and keeps the `claude plugin install --config` rerun only as its fallback.

## [0.33.1] - 2026-10-27

### Changed

- The README's generated "How to set these" block no longer restates Claude Code CLI and settings behavior as fact. Each upstream specific is now a link to the docs section that owns it (`/plugin` in a session, what an uninstall deletes and keeps, `pluginConfigs`), and what this repository measured stays in the plugin-reconfiguration convention.

## [0.33.0] - 2026-10-23

### Added

- The `report` return contract has a core `next:` field after `counts:`: suggested follow-ups, each a `/plugin:skill` with arguments and a one-line reason, `[]` when there are none. The contract also says to pair every code in text a person reads with its plain name.

## [0.32.0] - 2026-10-22

### Added

- **Dispatch briefs carry the Brief.** A new brief item quotes PLAN.md's Problem, Goal (with the Intent, Vision and conflict-preference lines), Out-of-scope and the load-bearing assumptions the phase depends on.
- **Worker discoveries.** Implementer reports gain a `discoveries:` field for stale dependencies, better options and assumption checks; the orchestrator records every non-STOP problem, open question and discovery.

- implement reads paved-path entries before editing

  /implementation:implement now resolves the standards index before its
  first edit and, when it has a paved-path row, reads only the entries for the
  concerns the paths it edits touch. A plan's per-phase criteria still win.
  With no row it does nothing extra.

### Changed

- `phase-verifier` now fails a criterion when the diff edits, deletes or skips a test or check file (test files, runner configs, lint and hook configs, check scripts, CI workflows, eval cases and graders) that the dispatch did not name. It lists the changed paths itself, and when it is handed a throwaway worktree it re-runs the check there with those paths restored from the base.

- The divergence ladder keeps Minor, Moderate and Major and defines them as proceed and note, flag and continue (a better option is logged, never adopted unasked), and stop and replan. Brief item 2 is the divergence clause's only owner and finishes in-fence work before reporting.
- Step 3.5 records an invented item as a `human-decision` entry when nobody can answer, grades a worker discovery on the Step 3 ladder instead of its own table, and completion fold-back writes dated pivot notes into PLAN.md.

- `/implementation:implement-dispatch` now matches `phase-verifier`: an unsanctioned edit to an existing test or check file is a FAIL, not a finding, and brief item 13 quotes the verifier's definitions of a test or check file and of a sanctioned edit. Step 3 checks every return against item 13, mechanical phases included, and the verifier applies the same rule at the phase boundary, handed the brief's item 13 sanctions.
- The orchestrator creates the throwaway worktree whenever the phase diff touches a test or check file, not only when holdout tests are on, and fills it with the full phase state, uncommitted and untracked changes included, so the verifier's base-restored re-run checks the actual implementation.

- `/implementation:implement-dispatch` briefs now carry a `Model and effort:` line. With no routing row, the orchestrator picks the model and effort from the complexity the phase's Brief or ticket states, names the matched row of the model-selection matrix and of the effort-levels table, and points at the dated upstream docs. A routing row's model still wins, and the existing wave, route-floor and trail-verifier rules stay above the pick.

- implement asks whether a finished block could be fewer lines

  The execution cadence gains a fewer-lines check in every mode: before the
  commit checkpoint, a block that can say the same thing in fewer lines with
  identical behavior is shrunk. It applies to the result `integration_posture`
  calls for.

### Fixed

- Step 3 described the `testing` plugin's `test_guards_enabled` hook as asking for a reason. It adds an advisory note, and denies an added skip or removed test block only under `rules: {test-weaken-block: error}`; it never asks.

## [0.31.0] - 2026-10-20

### Added

- A plan phase tagged `Review: architecture`, `security`, `code-design` or `concurrency` now gets that review at its boundary. `/implementation:implement` and `/implementation:implement-dispatch` invoke `/review:quality-gate architecture`, `security`, `code-design` or `slice concurrency` with the previous phase-boundary commit as `--base`, the plan's `Quality bar:` line when it has one, `--report-only`, and, for a worker's worktree, `--worktree`, and pass no rationale. The sequence is review, fix inside the phase fence, one re-review against the same base, then the acceptance verdict last. Any CRITICAL on the re-review goes to `DEVIATIONS.md` as a blocking `human-decision` and is escalated once, never looped. An untagged phase gets no review. Under an unattended permission mode that denies the review's worktree reads, the run logs the review as not run (`unverified`), lists it in the final report, and continues to the phase-verifier.

### Fixed

- `implement-dispatch` briefs, `implementer` and `scoped-implementer` tell a worker to name scratch files `<branch>-<purpose>` and never run a scratch script it did not write in this task, so parallel workers sharing one scratchpad stop running each other's leftover scripts.

## [0.30.1] - 2026-10-18

### Fixed

- The generated plugin options section of the README no longer claims which setup route most people prefer.

## [0.30.0] - 2026-10-16

### Changed

- `/implementation:implement` hands `/verification:confirm` the PLAN.md path at Step 5, and `/implementation:implement-dispatch` puts the PLAN.md's absolute path in each plan-driven worker brief (not under `--items` or holdout tests) and passes it on to Step 5, so a fresh session can read the Brief.

## [0.29.0] - 2026-10-14

### Added

- Three outcome eval cases for `implement` and four for `implement-dispatch` under `evals/`, and frozen trigger-probe sets for both skills under `probes/`.

### Changed

- `implement` and `implement-dispatch` have shorter descriptions, and `implement-dispatch` a shorter body that resolves its settings through one `Settings` section stating the three-layer rule once. Outcome eval cases and held-out trigger probes measured each change against the old text before it shipped. `implement`'s body is unchanged.
- `implement-dispatch` Competing attempts says an attempt's brief is items 1 to 14, matching the brief's fourteen items.

## [0.28.0] - 2026-10-13

### Added

- **No suppression to make a check pass.** `/implementation:implement` "Commit discipline" and the
  `/implementation:implement-dispatch` worker brief both carry the rule: adding a lint or
  type-checker suppression to turn a check green is not allowed, except for a proven false positive
  whose suppression line states the reason and, where the tool can name one, the rule id. A
  project's own instructions may override it. One eval case per skill.
- **`refactor_compat` sets what a refactor does with the shape it replaces.** `same-wave` (the
  default) updates all call sites and removes the replaced shape in that same change, unless code
  outside the repository (a public API, a published package) relies on it; `deprecate` keeps an
  adapter with a removal condition for every consumer. `/implementation:implement` refactor mode
  resolves it in `context/refactor.md` and reports the supplying layer. It is set per user in the new
  `refactor_compat` user config option and per repository in `docs/conventions/implementation.yaml`
  (schema `schemas/implementation.schema.json`), which wins; an invalid value is named and that
  layer dropped. An older release has no option for it and ignores the repository key. Three eval
  cases cover the default, the `deprecate` option and the repository file winning.
- **`integration_posture` sets how far a change reshapes the code around it.** `by-kind` (the
  default) redesigns the code a feature lands in as though the feature had been there from the
  start, keeps a fix or a config change minimal, and keeps a refactor to the plan's scope with
  behavior unchanged; `day-one` and `minimal` override the feature, fix and config kinds, never a
  refactor. `/implementation:implement` Step 0 resolves and applies it only when no approved plan
  exists (with a plan, `/planning:plan` has already written any redesign as work items), and a
  non-interactive run whose kind is ambiguous takes `minimal` and appends a `DEVIATIONS.md` entry.
  Step 0's scope line now names fix and config modes, `context/feature.md` and
  `context/bugfix.md` read the resolved value, and `/implementation:implement-dispatch` brief
  item 3 carries it to each worker. It is set per user in the new `integration_posture` user
  config option and per repository in `docs/conventions/implementation.yaml` (schema
  `schemas/implementation.schema.json`), which wins; an invalid value is named and that layer
  dropped, and the skill reports the supplying layer. Five eval cases cover the no-plan default,
  the ambiguous unattended run, the repository file winning, and the `minimal` and `day-one`
  values.
- `/implementation:implement-dispatch` brief item 9: a worker that provisions its own worktree runs
  the consumer's Workspace environment `setup` for it, read from the fetched default branch and
  skipped when the item's input is untrusted.
- **`verify_mechanical_phases` sends every phase to the fresh-context verifier.** Off (the
  default), `/implementation:implement-dispatch` keeps the mechanical carve-out: the orchestrator
  verifies a mechanical, behavior-preserving phase from the diff plus the build/test signal, and
  that phase's fresh-context verdict is the PR's verify stage. On, `implementation:phase-verifier`
  runs for every phase, mechanical ones included. `/implementation:implement` reads the same key
  at Step 4 and, when it is on, has a fresh-context verifier check mechanical phases too. An
  invalid value is named and falls back to `false`. It is set per user in the new
  `verify_mechanical_phases` user config option and per repository in
  `docs/conventions/implementation.yaml` (schema `schemas/implementation.schema.json`); `true` in
  either layer wins, and the skill reports the layer that supplied the value. The new settings
  page `reference/config.md` holds the resolution and root rules, and a plugin-level eval case
  under `evals/` checks that a repository `true` dispatches the verifier for a rename phase.
- **Planned breakage tells a declared red step from a regression.** When the plan's phase carries a
  `**Planned breakage:**` line, `/implementation:implement` records the failure set at the span's
  start and allows a red commit only when every new failure lies in the declared paths or test
  filter, with a body naming the span; any other failure stops the run, and Step 5's end gate is
  always green. `/implementation:implement-dispatch`'s build gate and phase-verifier brief apply
  the same rule, and the early push carries a red commit only before a pull request exists.
- **`drain_cadence` lets a long dispatch run hold worker returns.** `on-arrival` (the default)
  keeps `/implementation:implement-dispatch` reading each return as it comes in. `batched` holds a
  return that arrives while the orchestrator is composing a wave's fences, running a build gate or
  making a phase-boundary commit, reads it when that step ends, and reads every held return before
  the phase is marked `[DONE]`; the wave cap is unchanged. It is set per user in the new
  `drain_cadence` user config option and per repository in `docs/conventions/implementation.yaml`,
  which wins; an invalid value is named and dropped.
- **`code_writing` chooses between inline editing and dispatch.** `inline` (the default) keeps
  `/implementation:implement`'s current detection. `dispatch` adds a third orchestration signal:
  after Step 1's prerequisite check, an interactive run hands every plan phase to
  `/implementation:implement-dispatch`, which writes worker rows for the phases the plan leaves to
  the main session and dispatches them as `implementation:implementer`. It is set per user in the
  new `code_writing` user config option and per repository in
  `docs/conventions/implementation.yaml`, which wins; an invalid value is named and dropped. A
  plugin-level eval case under `evals/` checks that a repository `dispatch` reaches
  implement-dispatch for a main-window phase.
- **A lever check runs before one change is applied at many sites.** `/implementation:implement`
  Step 2 gains a multi-site step: before a block that applies one change at three or more sites,
  it invokes `/discipline:script-the-deterministic-work lever-check` when that skill is among the
  available skills, which resolves the discipline plugin's `lever_scope` setting and answers
  `build-a-lever` or `edit-by-hand`; without it, the `deterministic` rule applies (a lever only for
  a mechanical change) and the run says so. A lever is piloted on one hand-edited site and diffed
  before it runs on the rest. `/implementation:implement-dispatch` runs the same check before a
  fan-out of one change and before its `/batch` offer, and when one run of the lever covers every
  unit it dispatches one worker row for the lever instead of one row per unit. The setting has one
  home, the discipline plugin; implementation declares no key for it. Three eval cases cover the
  hand-off, the fan-out and an unavailable discipline skill.
- **`per_unit_check` sets how a multi-site change is checked.** Once the lever or the hand edit
  is ready, `/implementation:implement`'s multi-site step applies it under this key. `pilot` (the
  default) changes a small first batch of units, checks them, then changes the rest with one check
  at the end; the batch size points at the Claude Code best-practices "Fan out across files"
  section. `every` checks each unit before the next. It is set per user in the new
  `per_unit_check` user config option and per repository in `docs/conventions/implementation.yaml`
  (schema `schemas/implementation.schema.json`), which wins; an invalid value is named and that
  layer dropped, and the skill reports the supplying layer. Three eval cases cover the default
  pilot, `every` and the repository file winning.
- **Fix mode commits the focused fix first and each sibling fix later in the same PR**, replacing
  the rule that fixed every sibling in one commit, and its report shows the red run before and the
  green run after. `/implementation:implement` also checks data at the system's boundaries, syncs
  the base before the first check, reverts a block that did not move the failing check (to the
  span's start inside a planned breakage), lists design signals, names the default delivery
  orders, and ends with the choices made and the open decisions; feature mode deletes dead code
  first, names a domain structure before growing a conditional, and sweeps for a changed contract.
  Five skill eval cases and three plugin eval cases cover them.
- **Competing attempts for a phase the plan marks `multi-shape`.** `/implementation:implement-dispatch`
  gains a "Competing attempts" section: for a marked phase it creates one local worktree per attempt
  on `<branch>-attempt-<n>`, briefs each attempt with its own constraint from the plan, gives each a
  phase-verifier, picks among the passing ones by the plan's written selection rule (recorded as
  `attempt <n>: chosen by <rule clause>` or `attempt <n>: set aside by <rule clause>`), lands the
  chosen one with `merge --ff-only`, and removes the attempt worktrees through
  `/source-control:worktree cleanup` when it is available, keeping the branches. Attempts commit
  locally and never push, count against the wave cap, and run on `/multi-agent:route`'s worker
  fan-out model floored at the implementer binding (frontier attempts one at a time). When every
  attempt fails, the run routes back to planning with each verifier's gaps. `competing_attempts`
  sets the mode: `suggest` (the default) offers attempts on a marked phase with a cost line, and an
  unattended run makes one attempt and logs a `discovery` entry; `auto` runs them without asking;
  `off` ignores the mark. `competing_attempt_count` sets how many, a whole number from 2 to 5
  (default 3). Both are set per user in new user config options and per repository in
  `docs/conventions/implementation.yaml` (schema `schemas/implementation.schema.json`), which wins;
  an invalid value is named and that layer dropped. An older release has no option for either key
  and ignores the repository keys. Thirteen eval cases cover the modes, the layers, the model floor,
  the frontier limit, no push, the all-fail route, the fast-forward landing and the cleanup.
- **Refactor mode holds a phase's parity contract.** When the plan phase carries a
  `**Parity contract:**` line and `/testing:check-visual-parity` is among the available skills,
  `context/refactor.md` runs its `baseline` for the listed screens and states before the first
  structural edit and its `compare` at each green checkpoint, and treats a failing compare as a
  behavior change to investigate. One eval case covers it.
- **`/implementation:implement-dispatch` refuses unscoped briefs and keys verdicts to the head
  SHA.** It holds back any brief with a gap the plan, Brief and design leave open, names the
  missing items, and routes the row back as a divergence. Every brief carries a
  `Structure:` line naming the data structure the new logic is built on. A resumed run opens its
  `DEVIATIONS.md` additions with a run-boundary entry naming the session and the entries it did not
  write. Each phase verdict is recorded against the head SHA it judged, and a rebase or new commit
  before `[DONE]` voids it. An operator hold stops every running dispatched agent with `TaskStop`
  and dispatches nothing more. A gamed gate gets a tighter contract and a wrong gate a separate fix.
  Workers run where the session runs; cloud placement is the execution-target contract's. Five eval
  cases cover the refusal, the run-boundary entry, the head-SHA verdict, the structure line and the
  hold.
- **Refactor mode subtracts first and keeps a reshape only when reading gets easier.**
  `context/refactor.md` gains a subtraction step that lists unused imports and config keys,
  single-caller wrappers and unreachable branches (through `/code-tidying:audit-dead-code` when it is
  among the available skills, else a grep for callers) and commits their deletion first; says a
  passing typecheck or lint is not a pin; keeps a move only when it removes a branch or an invalid
  state, never when it only adds indirection; never edits a test, baseline or harness to go green
  and asks instead, except that a plan-declared contract change retargets or deletes the
  old-contract tests; and ends by naming where reader load fell or reverting. Under
  `refactor_compat: deprecate` each kept adapter also names a time box and a follow-up item. Four
  eval cases cover them.
- **An autonomous `/implementation:implement-dispatch` run ends with a trail review.** After the
  last phase's `[DONE]` and before Step 5, it dispatches `implementation:phase-verifier` once over
  `DEVIATIONS.md` and the run's diff, checking that each entry's evidence resolves, each states its
  outcome or `unverified`, each deviation has its four fields, and no departure from the plan goes
  unlogged. The model is `/multi-agent:route`'s verifier `single` variant when that skill is
  available (else the session model), raised to the strongest model any worker ran on. One
  `discovery` entry records the verdict and model. Interactive runs never run it; there is no
  setting.

### Changed

- **Reworded passages adapted from upstream skills in our own words.** In `/implementation:implement`, the
  default delivery order, design signals, the major-divergence redesign step, the completion reply
  and the bugfix, feature and refactor steps; in `/implementation:implement-dispatch`, the operator
  hold, the run-boundary entry, the four criteria of the deviation-trail review, the worker model
  line and the gate-fault gotcha. Every rule, threshold and setting stays the same.
- Reworded `/implementation:implement`'s design signals as a table with examples from this repository, and the bugfix and refactor examples, in our own words. Every rule stays the same.

- The `implementer` and `phase-verifier` agents and the `implement-dispatch` holdout-tests, command-evidence and native-batch references point at the exact Claude Code docs sections for subagent turn caps, subagent effort, `disallowedTools`, PostToolUse and PostToolUseFailure, the test-writer split and the bundled `batch` skill, instead of restating them. The verifier's reason for setting no `maxTurns` no longer claims a capped run stops with no error.

- **`implement-dispatch` runs independent plan phases in one wave by default.** Phases the approved plan's Execution shape puts in the same parallel wave now dispatch together without the user asking, instead of strictly one phase at a time. Fence composition, the one-writer rule, the wave cap, the wide-wave pilot and the frontier-tier rule count every row in the wave; each phase keeps its own build/test gate, `phase-verifier` and phase-boundary commit. A plan with a sequential shape still runs in order, and a phase running competing attempts runs alone in its waves. A phase routed to an agent team runs as one only when agent teams are enabled for the session; otherwise its rows go out as sub-agent workers one at a time, each brief carrying the earlier rows' returns. Sub-agent rows are dispatched without a `name` so they cannot launch as teammates. `implement_dispatch_wave_cap` now counts rows across every phase in a wave.

- `implementer` and `scoped-implementer`: a denial from the auto-mode classifier, a hook or a permission rule is a STOP; the worker reports the exact command and never reaches the same effect another way.

- The `implementer`, `scoped-implementer` and `phase-verifier` model-binding sections now state the rule for the Agent tool's per-call `effort`: a dispatcher omits it and never passes one below the agent's pinned effort.
- `implement-dispatch` briefs a worker waiting on CI to set each wait's timeout explicitly, sized to the CI run, and to check the run's state and wait again when a wait ends before CI does, pointing at the tools reference for the time-limit rules. The trail-review dispatch passes no per-call `effort`.

- `/implementation:implement-dispatch` dispatches one fix brief per pull-request head, after every check and review lane on that head has finished, carrying the failing checks, the open review threads and the verifier's failed criteria together, instead of one serial round per source of findings. Workers are also told never to wait with `pgrep -f` on a pattern their own command contains, and to stop their background waits before returning.

### Fixed

- **Implement routes to the Test stage before review.** `/implementation:implement` and `/implementation:implement-dispatch` now name the Test-stage skills in `## Next` (`/testing:plan`, `/testing:audit`, `/testing:run-e2e`), with `/review:quality-gate` once tests are planned, checked and green; the `testing`, `tdd` and `mutation-testing` skills that hand off name their successors too, so the graph runs implement, test, review, verify.

## [0.27.0] - 2026-10-11

### Added

- **`/implementation:implement-dispatch` runs a spec'd list of work items with no PLAN.md.** `--items <path>` takes a list whose entries carry targets and acceptance checks, dispatches the ready items in waves in dependency order (tracker blocked-by edges read through the tracker seam, edges the list declares, and shared targets) instead of plan-phase order, verifies each item against its own acceptance checks, and returns the held items with what blocks each. `--base <ref>` sets the ref every worker worktree is cut from and checked against before the first edit, such as an integration branch; without it the base stays the default branch. The worker agents' base check compares against the base the brief names.

### Changed

- scoped-implementer: a dispatcher passes no spawn `effort`, because the Agent tool's per-spawn `effort` would replace the `effort: medium` pin; the recheck trigger that fired is replaced.

- implementer, phase-verifier: the model and effort binding records are rechecked against their upstream pages after the latest model release and re-dated; the bindings are unchanged.

### Fixed

- **A worker's background CI wait survives the background time limit.** Where the Monitor tool is unavailable, `implementer` and `scoped-implementer` wait on CI or a long command with Bash `run_in_background`. That wait now passes an explicit `timeout`, so a long CI run in an unattended session (`-p`, the Agent SDK, CI, cloud) is started again on the stop notice instead of ending at the limit. Both agents point at the tools reference section on background time limits.

## [0.26.0] - 2026-10-10

### Changed

- `/implementation:implement` keys skipping the plan on the diff being quick to review and cheap to retry, not on file count, and routes back to the interview when the diff turns out not to be quick to review. A too-big, foggy effort found mid-build now routes to `/planning:interview`, which escalates to `/planning:wayfind`.

## [0.25.0] - 2026-10-10

### Changed

- `/implementation:implement-dispatch` holdout tests: the user approves one plain-language line per test before the first wave, an opt-in `Read` and `Edit` deny on the memory-slice root fences workers run as their own `claude` session, and a hash of the holdout files, rechecked before the verifier runs, is the gate a deny cannot replace.

## [0.24.2] - 2026-10-10

### Changed

- `implement-dispatch`: every worker brief now carries a clause to wrap each command that can block in a timeout, record a timeout as a FAIL, and never run an interactive command. Observed once, while implementing #6306 (PR #6669): a Phase 1 worker hung 2.5 hours on one unbounded Sanity Check command and had to be stopped; later briefs carried the clause and no phase hung again. Shipped on the maintainer's decision despite a single observation.

## [0.24.1] - 2026-10-09

### Fixed

- **`/implementation:implement-dispatch` drops the `cd <worktree> && <command>` exception.** Brief item 8 and the worktree-cwd gotcha now send a working-directory-sensitive build, test or lint command through its own directory flag (`make -C`, `npm --prefix`) or the wrapper's absolute path, and leave a command with neither to the orchestrator's main-side gate. A `cd` into a worktree outside the session's working directories prompts, so the exception brought back the denial the literal-path rule avoids (#6666).

## [0.24.0] - 2026-10-09

### Added

- **`/implementation:implement-dispatch` pilots one row before a wave wider than about 4.** It dispatches that row alone and confirms plan usage remains before sending the rest, because a usage limit hit mid-wave stops every worker at once. Eval 17 covers the pilot and the withheld rows. Evidence: 3 fleet lockouts on one lane, about 8 hours lost.
- **Both worker agents can use Monitor.** `implementer` and `scoped-implementer` list `Monitor` in `tools`, and the push-early brief clause tells a worker to wait on CI with `run_in_background` or Monitor, never a foreground `sleep` or `until` loop or `--watch`; both agents carry a drift record pointing at the Monitor section of the tools reference. Evidence: foreground CI waits cost about 41, 21-25 and 19 agent-hours a week on three fleet lanes.

### Changed

- **Worktree briefs anchor on the literal path, one plain command per call.** Brief item 8 and the cwd gotcha now require `git -C <literal path>` and forbid `VAR=` prefixes, loops, `$( )` and `cd` into the shared clone; the open "or a re-`cd` per call" is gone, and `cd <literal worktree path> && <command>` remains only for a command with no path or directory flag that reads its configuration from the working directory. Those shapes leave the permission fast path, where a headless worker is blocked. Evidence: 1,933, 670 and 270 such blocks on three fleet lanes.

## [0.23.1] - 2026-10-07

### Changed

- **Docs links ([#6498](https://github.com/melodic-software/claude-code-plugins/issues/6498)).** Citations of the retired `plugins-reference` and `discover-plugins` pages now point at the live pages that took over each section (`plugins/manifest-reference`, `plugins/components`, `plugins/cli-reference`, `plugins/loading`, `plugins/install`, and `settings-reference#pluginconfigs`). Quotes that moved with them are updated, and each re-verified pointer carries an as-of date of 2026-10-07.

## [0.23.0] - 2026-10-06

### Added

- `/implementation:implement` gains a `replace` mode (rewrite, migrate, port): keep the old implementation runnable, run a differential harness over a recorded corpus, normalize nondeterminism, keep an intentional-differences ledger the user signs off, report counts, use shadow traffic only on read-only paths, then delete the old code. Evidence goes to `/verification:confirm`. A recorded baseline proves sameness, not correctness.
- Refactor mode gains a characterization-test recipe: failing-assertion pins, scrubbing, a sabotage check, a separate commit, and what to do with each pin afterwards.
- `/implementation:implement-dispatch` makes existing test files read-only to workers outside a test-authoring phase (a return that edits one fails verification), and recommends the `testing` plugin's `test_guards_enabled` option for unattended runs.
- Opt-in holdout acceptance tests: written from the plan's acceptance criteria, stored outside every worker fence, and run by `phase-verifier` against the phase diff. Off by default; the hidden-tests trade-off is stated. The verifier runs them in an orchestrator-created throwaway worktree with runner configuration pinned from the holdout directory, treats test output as data, and reports any new or changed runner configuration or test setup file in a phase diff as a finding.
- A new command-evidence reference ranks command results: a run the citing agent made, then a harness-recorded log, never a worker's prose. `phase-verifier` cites only a check it ran itself or a harness-recorded log, never prose. No hook ships; the reference names the precondition to probe first.

## [0.22.1] - 2026-10-04

### Fixed

- **A self-provisioning worker confirms its branch base before the first edit.** Brief item 9 now tells a worker that provisions its own worktree to fetch and check that the new branch starts from the intended base, and to stop and report on a mismatch; both implementer agents carry the same duty when a brief omits it. Evidence: the `brief-confirms-worktree-base` eval case passed 2/3 with the plugin and 0/3 without, and one run where the skill fired still produced a brief with no base check (Pocock upstream sync row 9).

## [0.22.0] - 2026-10-04

### Added

- **The implement-dispatch brief carries the phase's design excerpt ([#6278](https://github.com/melodic-software/claude-code-plugins/issues/6278)).** Brief item 11 quotes the part of PLAN.md's `## Design` section the phase touches, or says `Design: none`, since a worker's worktree has no memory slice. Both implementer agents now treat that excerpt as binding like the acceptance criteria, and a phase that cannot honor it stops and reports.

## [0.21.3] - 2026-10-04

### Changed

- **Upstream plugin doc links repointed to the split `plugins/` pages ([#5962](https://github.com/melodic-software/claude-code-plugins/issues/5962)).** The README options block now links `plugins/cli-reference#plugin-install` for the `--config` flag, since the old `plugins-reference` page no longer carries that section, and `plugins/manifest-reference#user-configuration` for the `userConfig` schema.

## [0.21.2] - 2026-10-03

### Changed

- **`/implementation:implement-dispatch` names a context-usage line, not a hook, as a heavy-window
  signal.** context-usage now reports the zone through its mod's lines.

## [0.21.1] - 2026-10-02

### Changed

- **A plan refresh in the pull request body is written before a push, or after its CI run has
  finished, never right after it.** `/implementation:implement` Step 4 and
  `/implementation:implement-dispatch` Phase boundaries say so: a body edit re-runs every workflow
  that triggers on `edited`, beside the push's own run.
- **`/implementation:implement-dispatch` limits the early push to the time before the pull
  request exists.** A worker dispatched onto an open pull request commits as it goes and pushes
  once, after its whole change set passes its checks, since each push starts a full CI run and
  cancels the one in flight.

## [0.21.0] - 2026-10-03

### Changed

- **The `implementer` and `phase-verifier` bindings cover Workflow scripts.** An `agent()` call in
  a Workflow script this repository ships that names either agent never passes `effort` or `model`
  below the agent's binding, and omits both to keep it.

## [0.20.5] - 2026-10-02

### Fixed

- `plugin.json` no longer sets `$schema`. claude.ai's marketplace sync stripped it with a warning, and Claude Code ignores it at load time.

## [0.20.4] - 2026-10-02

### Changed

- **A phase boundary no longer writes a handoff and stops by default.** `implement` Step 4 treats
  the phases of one approved plan as one task: it still verifies, marks the plan, updates the status
  summary and commits, then routes the next step with `/session-flow:workflow`, handing it the
  PLAN.md path and the next phase. It writes a handoff entry and stops only on its own conditions:
  a model or domain switch, the end of the run, a user-only commit gate, or the work moving to
  another session. The status summary points at the PLAN.md path and next phase when no handoff
  was written. `implement-dispatch`'s heavy-window signal (Resident-vs-clear item (a)) routes the
  same way instead of clearing by default. Both skills gain a `## Next` naming
  `/review:quality-gate`, and new evals cover the routed boundary and the model-switch stop.

## [0.20.3] - 2026-10-02

### Fixed

- **`implement-dispatch` never runs a concurrent wave on the frontier tier.** When more than one
  `implementer` or `phase-verifier` will run at once and the session model or the upward route
  resolves to the frontier tier (`fable` or `best`), every agent in that wave runs at `opus`. The
  frontier tier is allowed only on a single, sequential dispatch: one security-surface or
  frontier-routed implementer at a time with its one verifier, and a single final verification.
  A phase that needs the frontier tier runs alone, as a wave of one: no other frontier-tier agent is
  in flight, and the wave's `opus` rows may run beside it. The session-model raise now applies to
  a single dispatch only, so a frontier session no longer lifts a whole wave. Inside a wave held at
  `opus`, the `phase-verifier`'s `opus` binding already meets the checked-work rule. The
  `implementer` and `phase-verifier` model-binding sections state the same limit. For generic
  dispatch routing, the skill points at `/multi-agent:route` when that skill resolves in the
  session.

## [0.20.2] - 2026-10-02

### Changed

- **`implementer` pins `effort: medium`, down from `high`.** A phase brief is scoped feature work.
  The pin record points at the model-config `medium` row and the cost guide's per-task comparison,
  as of 2026-10-02, rechecked at the next model release. The pin stays explicit so an
  orchestrator's lowered effort does not reach the worker.
- **`phase-verifier` pins `effort: high`, up from `medium`.** Its pin record points at the
  model-config `high` row and the advisor capability rule. Its model rule now reads as never weaker than the work it checks, and a phase routed
  upward passes the verifier the same tier.
- **`implement-dispatch` raises the `phase-verifier` to the model the phase's implementer ran on.**
  When a phase's implementer ran above the verifier's binding (the frontier alias for
  security-surface work, or a session model above it), the phase's one verifier gets a
  per-invocation `model` at or above that model, upward only, per the checked-work row of the
  "Model tiers" ladder. The raise used to follow the orchestrating session's model, so a phase
  routed upward under an `opus` session was certified on `opus`. `implementer`'s model-binding
  note no longer assumes a fast orchestrator root.

## [0.20.1] - 2026-10-02

### Fixed

- `implement-dispatch` points at the sub-agents page for model resolution order and notes
  that `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` overrides the frontmatter binding and per-call models;
  it is reported, not a reason to refuse dispatch.

## [0.20.0] - 2026-10-02

### Added

- **`scoped-implementer`: a Sonnet worker for phases the plan routes `sonnet`.** It binds `model:
  sonnet` at `effort: medium` and carries the same worker contract as `implementer`, copied inline
  between contract markers so a worker that skips a reference file still gets the scope fence,
  STOP rules and return shape. `scripts/agent-contract-sync.test.sh` fails when the two contract
  blocks, or the agents' `skills:` and `tools:` lines, differ.
- **`implement-dispatch` routes on the plan's `Model` column.** A `sonnet` row spawns
  `implementation:scoped-implementer` with an explicit `model: sonnet`, so a caller's standing
  per-spawn model cannot override it. Before that, the orchestrator reads the provider variables
  with `printenv`: on Bedrock, Agent Platform, Foundry, Claude Platform on AWS or Mantle with no
  `ANTHROPIC_DEFAULT_SONNET_MODEL`, the `sonnet` alias resolves to an older Sonnet, so the phase
  goes to `implementation:implementer` instead. No row or `opus` means `implementer`; security
  work and `frontier` rows dispatch `implementer` at the frontier alias. A per-invocation `model`
  on `implementer` still routes only upward.

### Changed

- The upstream records in `implementer`, `scoped-implementer` and `implement-dispatch` are links-only:
  each states our decision with a pointer to the exact docs section, an as-of date and a recheck
  trigger, and no longer quotes or paraphrases the sub-agents, costs, effort or model-config pages.

## [0.19.21] - 2026-10-02

### Changed

- The `implement_dispatch_wave_cap` option title carries its unit, "Dispatch wave cap (rows)", and
  its description fits 300 characters, per the plugin option naming convention
  (`docs/conventions/plugin-option-naming/`). The rest of the description moves to the README's
  "Option details".

## [0.19.20] - 2026-10-02

### Changed

- **The README's migration note no longer cites the marketplace `renames` map,** which the
  marketplace no longer carries.

## [0.19.19] - 2026-10-02

### Fixed

- The `implement` `argument-hint` uses Claude Code's official bracket notation: it lists the actions
  the skill accepts.

## [0.19.18] - 2026-10-01

### Changed

- References to the `claude-config`, `claude-memory` and `claude-ops` plugins now use their new
  names, `harness-config`, `harness-memory` and `harness-ops`.

## [0.19.17] - 2026-10-01

### Changed

- Removed `reference/topic-docs.md` and its binding to the repository's topic-docs convention, which no longer exists. Plans, specs and findings live in the pull request body, the linked issue and the memory slice.

## [0.19.16] - 2026-09-30

### Changed

- **The `/batch` Boundary bullet in `implement-dispatch` no longer asserts that the skill ships
  with Claude Code.** It keeps the provenance class, what the skill does and how it is invoked, in
  the native-references template form.

## [0.19.15] - 2026-09-29

### Changed

- **`phase-verifier` pins `effort: medium`, down from `high`.** It checks a phase against binary
  criteria, so the extra effort bought cost without changing the verdict. `implementer` stays at
  `high`.

## [0.19.14] - 2026-09-29

### Added

- **`implement-dispatch` carries a Boundary section for the bundled `batch` skill.** This skill
  executes an approved plan's phases; when no plan exists and the work is a large mechanical change
  that splits into independent PRs, the model offers the person-run `/batch` rather than invoking
  it.

## [0.19.13] - 2026-09-29

### Changed

- **A post-phase orchestrator source commit gets a fresh-context `phase-verifier` pass.** A source commit
  made after the last numbered phase is marked `[DONE]` is checked against its stated purpose before the
  push or PR, with no worker and the rationale withheld; `implement` Step 5 points back to the rule
  ([#3956](https://github.com/melodic-software/claude-code-plugins/issues/3956)).
- **`reference/run-end-outcome-verify.md` is removed.** The question it recorded is decided and the
  contract lives in `implement-dispatch`.

## [0.19.12] - 2026-09-29

### Changed

- **`implementer` and `phase-verifier` preload `testing:test-value`.** When a diff adds or changes
  tests, `phase-verifier` reports a new expected value with no named independent source as a
  finding outside the brief, not as a PASS/FAIL verdict.

## [0.19.11] - 2026-09-29

### Changed

- **`implement-dispatch` verifies behavior-changing phases and skips mechanical, behavior-preserving phases in every
  mode.** The fresh-context `phase-verifier` runs for any phase beyond a mechanical, behavior-preserving
  change; the orchestrator verifies the rest from the diff plus the build/test signal, matching `implement`
  Step 4 ([#4259](https://github.com/melodic-software/claude-code-plugins/issues/4259)). The
  `phase-verifier-mandate` reference is removed, and its eval case covers both paths.

## [0.19.10] - 2026-09-29

### Changed

- **`implement-dispatch` states each rule once.** One-writer-per-worktree, fence composition and the
  wave-cap explanation keep one full statement and the later restatements point to it, so the
  duplicate-rule check from [#4279](https://github.com/melodic-software/claude-code-plugins/issues/4279)
  returns 1 per rule again. The build/test gate timing names its commit-authority exception, and the
  index-lock claim no longer asserts git internals.
- **The compaction re-attach slice keeps the phase-verifier rule** ([#4255](https://github.com/melodic-software/claude-code-plugins/issues/4255)),
  including the interactive mechanical carve-out, and `reattach-slice.test.sh` pins it with the other
  four gates.
- **`implement` Step 5 requires a stated skip.** A run that ends without outcome verification against the
  Brief's outcome criteria says so, with the reason, in the handoff summary or `DEVIATIONS.md`
  ([#3956](https://github.com/melodic-software/claude-code-plugins/issues/3956)).
- **The phase-verifier and run-end park records describe current behavior only.** They no longer claim
  an owner decision, and the mandate text is unchanged
  ([#3956](https://github.com/melodic-software/claude-code-plugins/issues/3956),
  [#4259](https://github.com/melodic-software/claude-code-plugins/issues/4259)).
- **One quoted, dated record for the `PowerShell` tool-cage claim** in `implementer`; `phase-verifier`
  no longer restates it ([#4272](https://github.com/melodic-software/claude-code-plugins/issues/4272)).
- **README and `implement_dispatch_wave_cap` wording.** The skill count and the verifier-Bash pointer are
  corrected, and the option states that the cap bounds all worker rows in flight in a phase, with rows
  that share a worktree under `worker` authority further serialized.

## [0.19.9] - 2026-09-28

### Changed

- **Argument hints** on `implement`, `implement-dispatch` stay inside the 100-character house style
  ([#3542](https://github.com/melodic-software/claude-code-plugins/issues/3542)).
  Examples, defaults, and flag catalogs that exceeded the budget now live in the skill body.

## [0.19.8] - 2026-09-28

### Changed

- **`implement-dispatch` keeps its gates inside the compaction re-attach slice ([#4255](https://github.com/melodic-software/claude-code-plugins/issues/4255)).** One-writer, inconclusive returns, major-divergence stop, and the refusal to treat a worker's green claim as the build signal sit in the first 20,000 bytes. Later phase-boundary procedure stays behind that cut.

## [0.19.7] - 2026-09-28

### Added

- **`implement_dispatch_wave_cap` userConfig option.** The operator can set how many worker rows
  of one phase `implement-dispatch` runs at once. It declares no default, so unset keeps the
  internal 3–5; a caller's `--wave-cap` still takes precedence for its invocation (#4272).
- **`implementer` and `phase-verifier` list `PowerShell` in their `tools`.** A Windows worker or
  verifier can run `.ps1` and pwsh-native commands directly instead of launching pwsh through
  Bash, and briefs no longer carry that invocation form by hand. On a host without the
  PowerShell tool the entry resolves to nothing and Bash remains. The README notes that narrowing
  the verifier now needs `PowerShell(...)` deny rules beside the Bash ones (#4272).

## [0.19.6] - 2026-09-28

### Changed

- **`implement-dispatch` run-end keeps the Step 5 `/verification:confirm` route; post-phase
  worker/verifier pairing is parked
  ([#3956](https://github.com/melodic-software/claude-code-plugins/issues/3956)).**
  `skills/implement-dispatch/reference/run-end-outcome-verify.md` records Option A and the
  unpaid route.

## [0.19.5] - 2026-09-28

### Changed

- **`implement-dispatch` keeps the per-phase fresh-context verifier mandate; an opt-out is
  parked ([#4259](https://github.com/melodic-software/claude-code-plugins/issues/4259)).**
  `skills/implement-dispatch/reference/phase-verifier-mandate.md` records Option A and that the
  verifier does not replace implement Step 5's end gate.

## [0.19.4] - 2026-09-28

### Fixed

- **`implement-dispatch`: a wave's fences are composed together before dispatch.** Each brief
  enumerated its own ALLOWED and FORBIDDEN paths, but nothing compared the rows of one wave, so a
  path in one row's ALLOWED set and nobody's FORBIDDEN list could be edited by two rows without
  tripping the divergence-escalation clause. The rows of a wave now hold ALLOWED sets that are
  disjoint by file path written (not by worktree), each row's FORBIDDEN list carries its siblings'
  paths, briefs list paths without naming an owner, and rows that will not split disjointly run in
  sequential waves.

## [0.19.3] - 2026-09-28

### Fixed

- **`implement`: the phase-boundary ritual invokes the handoff last.** Step 4 invoked
  `/session-flow:handoff`, whose STOP gate ends the turn, as item 2, before the status summary,
  the commit and the resume prompt, so the documented order could not be followed. The ritual
  now runs verify and mark, status summary, commit, then the handoff entry (or the fallback
  note) as the final item. The status summary points at the handoff by its `phase-N` topic,
  since the file does not exist yet when it is written, and the resume prompt is the handoff's
  own copy region, with the same two skip conditions. `implement-dispatch` cites the commit as
  Step 4 item 3 (#3711).

## [0.19.2] - 2026-09-27

### Added

- `report` ships a byte-identical copy of discovery's return contract. `implementer` and `phase-verifier` preload `implementation:report`.

## [0.19.1] - 2026-09-27

### Fixed

- **`implement-dispatch` defines the wave, and one git writer per worktree binds under both
  commit authorities.** A wave is a batch of one phase's worker rows, each an independent brief
  with its own disjoint fence, and `--wave-cap` bounds the rows in flight at once; waves never
  span phases. 0.18.0 added commit authority `orchestrator` with its single-committer
  Concurrency rule (#4511), but that rule bound only under `orchestrator`. Under the default
  `worker` authority, rows that share a worktree now run one at a time whatever the cap, since a
  worktree has one index and one HEAD; concurrent rows in a shared worktree need `orchestrator`.
  The wave-cap eval now runs its rows under `orchestrator`, and a new eval covers two `worker`
  rows sharing a worktree (#4262).

## [0.19.0] - 2026-09-27

### Changed

- **`implement-dispatch`: a resident phase boundary runs a reduced ritual.** When the orchestrator
  stays in the window and dispatches the next phase, the boundary runs the acceptance verdict,
  plan marks, a `DEVIATIONS.md` entry, and mark-then-commit. The handoff entry, status summary,
  and resume prompt now run only when the orchestrator clears, a model or domain switch is
  pending, or the run ends: a resident orchestrator was their only reader, and it already held
  their content.
- **`implement-dispatch`: each worker-brief rule is stated once.** The brief step is a numbered
  checklist. The worktree-anchoring, comment-hygiene, exec-bit ordering, and push-early rules
  live only in Gotchas, and the checklist names them there instead of restating them in other
  words.
- **`phase-verifier`: its read-only contract names the concrete prohibition.** It never re-runs a
  build, render, format, or lint script that writes files; it reads the committed output instead.
  The README documents the `permissions.deny` Bash-rule recipe, the one instrument that narrows
  its `Bash`, and that recipe's matching limits.

## [0.18.1] - 2026-09-27

### Fixed

- `implement`'s feature context names .NET scaffolding skills by class (a C# MCP-server scaffold, a .NET project-template skill), resolved from what the session has installed, instead of routing to `dotnet-ai:mcp-csharp-create` and `dotnet-template-engine:template-instantiation`, which this marketplace does not ship (#4119).

## [0.18.0] - 2026-09-26

### Added

- **`implement-dispatch` and `implementer`: the orchestrator can keep commit authority.** A brief
  that declares commit authority `orchestrator` gets a worker that edits files only: it never
  stages, commits, pushes, or provisions a worktree, and returns its changed and untracked paths
  instead of a commit sha. The orchestrator verifies the uncommitted tree, then commits source and
  plan marks together at the phase boundary and pushes per the plan's push rule. A
  plan whose worker fence forbids staging, committing, or pushing can now run through the
  implementer instead of a generic subagent. The mode is declared, never inferred from a fence;
  commit authority `worker` stays the default, so existing briefs behave as before.

## [0.17.0] - 2026-09-23

### Changed

- **`implement-dispatch`: a phase boundary is not a stopping point in autonomous mode.** The
  status summary and resume prompt are followed by the next dispatch in the same turn unless a
  resident-vs-clear condition calls for a clear; otherwise the run
  stops only on Major divergence, when blocked on the human, or before a destructive,
  hard-to-undo, or outward action the plan does not cover.

## [0.16.8]

### Fixed

- **`implementer`: the spawn-depth claim carries the recheck trigger it was missing.** The body
  restates that Claude Code withholds `Agent` from a subagent already at the nesting-depth limit,
  with the sub-agents page as its basis and a 2026-08-10 as-of date, but named no re-derivation
  event, so the record was three of the four parts the upstream-drift convention requires. The
  trigger is now stated: a release note moving the nesting-depth default or changing what
  `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH` controls, or that page no longer stating the tool is
  withheld at the limit. The claim, the basis, and the date are unchanged.

## [0.16.7]

### Changed

- Cite the marketplace `docs/` doctrine files by their lower-kebab names (`docs/plugin-philosophy.md`, `docs/migration-playbook.md`, and siblings); the files were renamed and the old uppercase paths no longer resolve.

## [0.16.6]

### Fixed

- **`implement-dispatch` states the current subagent model resolution order.** The body ranked
  `CLAUDE_CODE_SUBAGENT_MODEL` first and told orchestrated runs to keep it unset so it could not
  undercut the frontmatter binding. Upstream reversed that order in v2.1.251: the per-invocation
  `model` parameter ranks first, frontmatter second, the environment variable third, and the main
  conversation's model last. The variable is a fallback for subagents that bind neither, so it
  cannot undercut a frontmatter binding and the keep-it-unset instruction protected nothing. Both
  the Step 2 parenthetical and the capability-tier gotcha now state the current order, dated, with a
  recheck trigger.

## [0.16.5]

### Changed

- **Every markdown surface in the plugin passes `/ai-slop:audit`.** Em dashes in the plugin's own
  prose (this changelog, both agent definitions, the topic-docs reference, and the implement
  skill's feature, bugfix, refactor and gotchas contexts) are rewritten as a comma, a period, a
  colon where a definition or list follows, or a restructured sentence. No phase gate, acceptance
  criterion, or dispatch rule changed.
- **`reference/artifact-protocol.md` is untouched.** Six plugins carry byte-identical copies of it,
  held in step by `scripts/validate-plugin-contracts.mjs`, and it carries no em dash, so the
  campaign leaves it exactly as it is.
- **`seam` keeps its name where the repository defines it.** `## Model binding (the dispatch seam)`
  is shared byte-identical across both agent files, `dispatch seam` is live vocabulary in the
  autonomy plugin's scripts and schema, and `docs/conventions/seam-phrasing/` defines the term.
  Renaming it in three files would fork the vocabulary and move two anchors. Reflexive uses became
  the concrete word.
- **The plugin's markdown is declared in `scripts/em-dash-purged-paths.txt`,** so the gate defends
  it from here on.
- **Changelog, in-place wording corrections to released entries:** the same rewrite was applied
  inside
  `[0.15.3]`, `[0.15.2]`, `[0.15.1]`, `[0.15.0]`, `[0.14.0]`, `[0.13.2]`, `[0.13.0]`, `[0.12.1]`,
  `[0.12.0]`, `[0.11.0]`, `[0.10.0]`, `[0.9.2]`, `[0.8.0]`, `[0.7.8]`, `[0.7.7]`, `[0.7.6]`,
  `[0.7.4]`, `[0.7.3]`, `[0.7.2]`, `[0.7.0]`, `[0.6.0]`, `[0.5.0]`, `[0.4.0]`, `[0.3.0]`,
  `[0.2.0]`, and `[0.1.0]`. Wording only; every entry's facts are unchanged.

## [0.16.4]

### Changed

- **implement:** the inert `shell: bash` frontmatter key is dropped, since no injection remains in the file (prompt-audit follow-up F12).

## [0.16.3]

### Changed

- **`implement`:** Step 0 states the scope discipline directly (simplest change, surgical edits,
  no unrequested additions) and drops the "think before coding" scaffold and the external
  karpathy-guidelines invocation; the divergence ladder says "research before declaring something
  impossible" at normal volume; the caps emphasis in the orchestration-mode note, the scope-fence
  table, the over-correction guard, and the mark-then-commit rule is lowered to plain prose; Step 4
  keeps the task granularity and completion criterion and drops the task-list mechanics; the
  Step 5 self-review gains two items (no scratch scripts committed as tests, no changes outside
  the task); the Gotchas section routes new failure patterns to the project's memory slice instead
  of the plugin's own file; the pre-compute note and the plugin-split note no longer narrate
  history. `context/gotchas.md` drops the one-line reminders block and the append-here footer and
  states its intake rule; `context/bugfix.md` and `context/refactor.md` drop the `dotnet-diag` and
  `dotnet-msbuild` skill pointers, which name plugins no installed marketplace provides. Eval 4
  asserts the new wording.
- **`implement-dispatch`:** the eight caps `MUST` markers become plain statements; the
  resident-vs-clear rule now defaults to staying resident and clears on a harness or operator
  signal, never on the orchestrator polling its own context statistics; cadence step 2 tells the
  orchestrator to keep working while a wave runs; the convention-registry aside leaves the
  deviation-log section.
- Applied from the 2026-09 prompt-audit against Claude Fable 5.1
  (docs/specs/prompt-audit-skills-2026-09.md).

## [0.16.2]

### Fixed

- **`implement`:** the git pre-compute lines moved out of `## Pre-computed context` into a
  "Repository context. Gather first" body section of individual Bash calls, one command per call,
  each `head` bound kept inside its command and a failure read as an unknown value. The harness
  composes a skill's whole pre-compute block into one shell invocation, and a worktree-isolated
  session refuses a git-bearing compound command, which blocked these skills from loading inside a
  worktree. Same shape as the worktree skill's fix in #1619. Non-git pre-compute lines stay where
  they were. The pre-flight branch check names the gathered branch.

## [0.16.1]

### Changed

- **`implement` Step 4 item 2's absent-`session-flow` fallback now carries the engine-shaped
  rails prompt.** The fallback described the note's sections and stopped, so it wrote a file and
  printed nothing a fresh session could paste. It now ends with the copy region in exactly the
  engine's shape: the copy-instruction line, the U+2500 rails, the `Read @` directive,
  `Prior session:`, `Handoff origin:`, and `Next:` with its one to five headline lines (or
  `Next: none (closed)` alone, for a closing handoff). The `Next:` block is not optional: the
  engine's rails check requires it, so a fallback prompt without it fails validation. The
  present-plugin sentence gains that the note is never written free-hand. Ritual item order
  (1 to 5) is unchanged.

## [0.16.0]

### Added

- **Deviation-log convention: typed entries, interactive opt-in, and a completion fold-back.**
  `implement-dispatch`'s "Divergence in non-interactive runs" contract gains entry types
  (plan-confirmed / discovery / deviation / human-decision, the last marked blocking or
  non-blocking) and four deviation fields (plan said / found / chose / revisit), stated as this
  plugin's own output contract for its own log file, never a format imposed on consumer repos.
  `implement` Step 3 gains the interactive opt-in (same log, same contract, for long or
  contested sessions), and Step 5 gains a deviation fold-back item: read `DEVIATIONS.md` at
  completion and emit one plan-amendment bullet per unresolved entry. Recorded trigger: when a
  second plugin reads `DEVIATIONS.md`, the marketplace's convention-registry rule fires and the
  contract graduates to an owner doc. Adopted from the "Finding Your Unknowns" corpus at the
  integration sign-off (E1, E2; provenance in `docs/FINDING-YOUR-UNKNOWNS.md` in the
  marketplace repository). Evals extended in both skills.

## [0.15.9]

### Changed

- **`reference/artifact-protocol.md` synced to protocol version 3** (topic-docs contract v3.0.0
  flip): `INDEX.md` joins the memory-tier artifact kinds, topic slices are recursive, and entering
  a slice follows the contract's read-first binding (cited, not restated). Copy stays
  byte-identical to `docs/PLUGIN-ARTIFACT-PROTOCOL.md`.

## [0.15.8]

### Changed

- **Dynamic-context probe fallback made reachable.** The working-tree-status injection piped its
  probe into `head` before `||`, so the fallback could never run and a failed probe rendered an
  empty string under a label that reads as a clean tree. The fallback now sits in a brace group with
  the probe and the cap applies outside it. Whole-repo extract-ssot sweep.

## [0.15.7]

### Changed

- **Grammar repaired where the em-dash purge left a sentence broken.** `skills/implement-dispatch/SKILL.md`, `skills/implement/SKILL.md`. The #2891 substitution replaced a dash without restructuring the sentence, leaving a verbless fragment or a comma splice. Wording only; no rule changed.
- **Authoring-doctrine pass over `README.md`.** Fixed sentences that parsed two ways. Every edit was verified against the file by an agent that did not propose it. Prose only; no behavior, contract, or trigger phrase changed.

## [0.15.6]

### Changed

- **`implement`'s gotcha reminders moved into `context/gotchas.md`, which no pointer reached.** The
  spoke was dead within its own skill: its three siblings are cited from the Step 0 mode table and
  it was not, while `SKILL.md` carried a `## Gotchas` heading inline instead. The eight bullets moved
  byte-identical, and `SKILL.md` now points at the spoke with a read condition. One of the eight did
  not move down: "config/docs changes still need verification" restated no owning step, and Config
  is the one mode whose dispatch row loads no context file, so demoting it to on-demand would have
  weakened it. That rule folded up into the Step 0 Config row instead, where the Config path
  necessarily reads it. Docs-hygiene sweep, L2-progressive-disclosure.

## [0.15.5]

### Changed

- **The commit-checkpoint step names the section it depends on.** "See below for commit discipline"
  named neither the section nor what the reader gets, and the rules sit past an intervening section,
  so the step was executable without ever reaching them. Docs-hygiene sweep, L7-write-for-agents.

## [0.15.4]

### Changed

- **Instruction-surface de-slop (#2891, implementation cluster).** Rewrote this plugin's `README.md` and every
  `SKILL.md` to drop em dashes under the repo's zero-tolerance house policy, using
  `/ai-slop:audit fix` semantics: periods or commas, or a restructured sentence, never
  parentheses, en dashes, or a spaced hyphen as a stand-in. Meaning stays; only the mark
  and the sentence break change.

## [0.15.3]

### Changed

- Normalized fleet-wide framing this plugin restates (cross-vendor advisor
  fallback, untrusted-content posture, attribution/idiom prose, as touched) to the canonical
  SSOT wording, operable text kept inline with provenance-only citations (#2698).

## [0.15.2]

### Fixed

- **`implement-dispatch`'s unverified-versus-omitted rule names the lanes it borrows from.** It
  read "the same grounding rule the loop lanes apply to their cycle reports", an unresolvable
  pointer for a consumer who installs `implementation` alone and has never met that phrase. It now
  names `work-items:work-loop` and `source-control:babysit-loop`, which is what 0.15.0's own
  release note already told a changelog reader the rule cited. The wording deliberately echoes
  theirs: same reason, same unwatched-run failure mode, so a reader who has seen one recognizes the
  other.

## [0.15.1]

### Changed

- **Cross-skill chains name the Skill tool (#3002).** In `implement`: the Karpathy pre-execution
  checklist, its scope-creep and major-divergence replan routes, its research escalation, the
  pre-PR sequence read (`/session-flow:workflow pre-pr`), the config/docs verification note, and
  all four rows of its handoff table. The mid-implementation research row and the pre-PR-sequence
  row were left bare beside two rewritten siblings. In `implement-dispatch`: the main-side
  build/test in both the cadence step and the integration table, the worker's worktree provisioning
  (`/source-control:worktree`), and the inline-routed hand-back.
  Wording only. Routing thresholds, gates, and step order unchanged.

- **`implement-dispatch`: citations to `/implementation:implement`'s NAMED STEPS stay citations
  (#3002).** The first pass rewrote "run the `/implementation:implement` 'Step 1: Prerequisite
  Check' preflight" into "invoke `/implementation:implement` via the Skill tool and run its
  'Step 1…'", and did the same to the Step 3 divergence ladder, the Step 4 phase-boundary ritual,
  and two integration-table rows. Those are different actions: the text says to APPLY another
  skill's enumerated checklist here, not to hand control to it. Handing control to it is a
  re-entry hazard, since `/implementation:implement`'s Step 0 detects worker routing and chains
  straight back into this skill. All five sites are back to the citation form, and the
  Prerequisites paragraph now says outright that the criteria are enumerated in place and names
  the loop it would otherwise create. Genuine whole-skill hand-backs (the inline-routed cadence
  hand-back, and "All phases complete" → Step 5) keep the invocation phrasing.

## [0.15.0]

### Added

- **`implement-dispatch`: the autonomous deviation log is now append-only, and each entry carries
  its evidence and its outcome.** Absorbed from an upstream cursor/plugins skill
  (`docs/upstream/cursor-pstack.md`, the `show-me-your-work` section). `DEVIATIONS.md` already
  recorded what was planned, what was done instead, why, and the blast radius; it said nothing about
  whether the entry could be edited later, how an entry should be backed, or whether the choice
  actually worked. Four rules close that: append and supersede rather than edit, because rewriting
  history hides the reversal a PR reviewer most needs to see; evidence is a pointer (a SHA, a
  `file:line`, a test name) and preferably one a committed script produced, so the reviewer can
  re-run it rather than believe it; an entry carries its outcome and says `unverified` rather than
  reading as settled; and one entry is one decision, because an entry that does not fit on a line or
  two is a decision that is not crisp yet.

  The unverified-versus-omitted rule deliberately cites the grounding discipline
  `work-items:work-loop` and `source-control:babysit-loop` already apply to their cycle reports
  rather than restating it a third time: same reason, same unwatched-run failure mode.

  Selected as the landing site after checking every audit-trail surface in the fleet: this is the
  only one that is a decision trail written by the acting agent at decision time. The others are a
  change inventory, loop counters, a hook-wired notification record, an in-place status comment,
  OTel spans whose contract forbids a parallel schema, and a human-attested return record that says
  outright it is "not activity". That table is in the provenance file, and it is why this landed as
  an absorb into one consumer instead of a marketplace convention.

## [0.14.0]

### Changed

- **`implement`'s completion handoff stops prescribing its own pre-PR order (closes #3047).**
  Step 5 is titled *"Hand off to the pre-PR sequence"* and then prescribed an order that sequence
  forbids: `/verification:confirm` first, review after. `session-flow`'s `pre-pr.md` puts review at
  step 2 and outcome verification at step 7, with the simplify pass (4–6) between them. Under
  this skill's order, `confirm` rendered its verdict on pre-simplify code and the simplify edits
  shipped unverified.

  Both sites (step 5 and the chaining table's completion row) now read **review → verify → PR**,
  with every presence gate intact: `/review:quality-gate`, then `/verification:confirm` once the
  diff is final, then `/source-control:pull-request`, each gated on its plugin being installed and
  each keeping its stated fallback. Step 5 also now points at
  `/session-flow:workflow pre-pr` (gated) for the sequence itself, so the handoff names its
  destination instead of paraphrasing it.

  This was a one-surface correction, not a coin flip between two doctrines. The `verification`
  plugin's **own** chaining table already fired on "review gate passes (no blocking findings)" →
  suggest `/verification:confirm`, and suggested the PR flow only after a CONFIRMED verdict. The
  skill that renders the verdict, the skill that lists the sequence, and the plugin that opens the
  PR all agreed; this handoff step was the lone dissenter. The order now has an owner doc,
  `docs/conventions/pre-pr-ordering/`, which both surfaces cite.

## [0.13.2]

### Changed

- **Upstream doc stamps re-verified against the live pages (2026-08-10).** Each dated claim below was re-checked against the complete raw markdown source of the page it cites (`https://code.claude.com/docs/en/<page>.md`), not a summarized fetch, and each was confirmed by a verbatim quote before its stamp was refreshed. No claim changed; only the verification dates moved.

  - `agents/implementer.md`: a subagent at the spawn-depth limit doing its delegated work itself
    and returning one summary (subagents reference), quoted verbatim.
  - `skills/implement-dispatch/SKILL.md`: the subagent model resolution order
    (`CLAUDE_CODE_SUBAGENT_MODEL`, then the per-invocation `model` parameter, then frontmatter,
    then the main conversation's model).

## [0.13.1]

### Changed

- **`/implementation:implement`'s `description` now uses `Use when:`.** Its routing phrases sat
  behind a lowercase `use for`, which the skill-quality gate does not recognize as trigger phrasing.
  `'build this'`, `'write the code'`, `'make this change'` and `'apply the plan'` join the four
  already there, all of which are preserved verbatim.
- **`/implementation:implement-dispatch` gained typed trigger phrases.** Its `Use when` clause
  described a *state* ("the plan routes phases to worker surfaces") with no phrase a user would
  type, so the gate saw no trackable trigger at all. `'dispatch this to workers'`,
  `'run this with subagents'`, `'execute the plan in parallel'` and `'fan the plan out'` now precede
  that condition, which is retained.

## [0.13.0]

### Removed

- **The bare `/<skill>` alias for this plugin's skills.** Their `SKILL.md` files no longer
  declare a frontmatter `name`. The field is optional and defaults to the directory name, so
  declaring it only restated the path while registering a second, unnamespaced command, which
  the slash-command picker then echoed back as `/plugin:skill (skill)`. Invoke a skill by its
  namespaced command; the command itself is unchanged.

## [0.12.1]

### Added

- **The TDD cadence now defines "minimum to pass" so it cannot be satisfied by gaming the
  assertion.** "Implement the minimum to pass (green)" is exactly the phrasing a literal model can
  meet by hardcoding the test's expected values, special-casing its inputs, or weakening the
  assertion. Step 2 now states that the minimum means the smallest *correct* implementation, and
  requires a deliberate, stated correction when the test itself is wrong.
- **`feature.md` gained a gold-plating pitfall.** Its sibling `bugfix.md` has carried "Fix minimally"
  all along, and `SKILL.md`'s scope-creep guard only routes a *bigger task* back to planning. It
  never addressed building beyond an agreed slice. The new pitfall sets the bar at a second caller
  existing rather than being anticipated.

## [0.12.0]

### Changed

- **`implement`: the mid-phase handoff no longer triggers on a self-estimated context budget.** The
  guidance read "Mid-phase handoff is still appropriate when context is heavy or a pause is
  imminent", which asks the model to judge its own window and hand off on that judgment. That is the
  shape the `claude-config` instruction-audit catalog's check I23 detects, and the same clause was
  removed from `session-flow`'s `handoff` in this pass. The licensed triggers are now an imminent pause, the
  user's report, an instrument that measures the window, or visible drift in the responses; a budget
  reading is a measurement, not a decay signal. Writing the ad-hoc note stays exactly as valuable as
  before. Only the trigger that invented the occasion is gone.

## [0.11.0]

### Changed

- **The phase-worker brief now states why the phase exists**, alongside the scope fence, the
  divergence-escalation clause, the project invariants, the acceptance criteria, and any model
  routing. This is the highest-stakes dispatch surface in the marketplace, since its workers edit
  source, and it was specifying every boundary and no intent.
  - A fence and a reason do different jobs, and the brief said so only halfway: a fence states what
    a worker may not touch, and a worker that knows only its boundaries resolves every *in-bounds*
    ambiguity toward the literal brief instead of the outcome. That is how a phase comes back
    conforming and useless: passing its scope fence, passing its acceptance criteria as written,
    and not being the change that was wanted.
  - Sourced from Anthropic's Fable 5 prompting guide, "Give the reason, not only the request", which
    names long-running agents drawing on multiple workstreams as the case where intent matters most.

## [0.10.0]

### Added

- **Structural capability-tier model bindings at the dispatch seam (`#1649`).** Two new plugin
  agents, `implementer` and `phase-verifier`, carry an explicit `model` frontmatter binding of the
  strong capability tier's current alias, replacing the default `inherit` that let a fast
  orchestrator root silently run implementers (and their verifiers) at orchestrator strength.
  `implement-dispatch`'s cadence now dispatches workers as `implementation:implementer` (step 2)
  and the phase-boundary verifier as `implementation:phase-verifier`, reserving the per-invocation
  `model` parameter for upward (frontier-tier) routing only, with a gotcha documenting that a set
  `CLAUDE_CODE_SUBAGENT_MODEL` (any value but `inherit`) outranks the binding. Tier definitions
  stay order-defined and family-agnostic per the marketplace's loop-lane convention §3. The alias
  binding lives only at this seam, and the verifier binds never weaker than the implementer it
  checks. Frontmatter binds a floor, not a session-relative value, so both the cadence and the
  agent bodies record the upward-only override duty when the session's model resolves above the
  binding (per the plugin philosophy's session-relative ladder). Each agent also declares an
  explicit tool cage, a change from the previously ungoverned generic-subagent tool surface: the
  implementer grants file edit, search, shell, web research, skill invocation, and nested dispatch
  (that last one conditional, since the harness withholds `Agent` from a subagent at the spawn-depth
  limit whatever the `tools` list says); the phase-verifier bars Edit/Write and agent spawning, with
  Bash retained for inspection (stated as the cage it is, not as "read-only", per the plugin
  philosophy's named-agent bar). Both also bind `effort` rather than inheriting the session's level,
  matching this marketplace's other named agents. A model binding alone would still let an
  orchestrator that lowered effort for its own bookkeeping lower it for the phase work. Neither
  agent sets `maxTurns`, unlike every `discovery` and `review` agent in this marketplace (all of
  which cap, between 25 and 40). The documented semantics are that the
  field is the "maximum number of agentic turns before the subagent stops"; *applied inference,* not
  a documented claim: a stop is not a failure signal, so the return an orchestrator receives from a
  capped verifier that outran its budget is a truncated report shaped exactly like a verdict. The
  phase-verifier is therefore contracted to return INCONCLUSIVE rather than a partial PASS, and
  `implement-dispatch`'s phase-boundary clause makes that return re-dispatch a fresh verifier
  against the named gap instead of marking the phase `[DONE]`. The implementer is uncapped for the
  narrower reason that a phase's length is set by its brief. That is a real exposure, since its cage
  grants edit and shell, and the brief's scope fence rather than a turn budget is the control for it.
  (Frontmatter `model` and `effort` values, the env → parameter → frontmatter → inherit resolution
  order, the `maxTurns` definition quoted above, and the depth-limit `Agent` withholding verified
  against <https://code.claude.com/docs/en/sub-agents>, 2026-07-27.)

## [0.9.2]

### Changed

- **`implement`: the phase-boundary handoff step no longer restates `session-flow`'s save-point
  section list.** It carried a reordered, partial copy of that taxonomy which had already drifted
  from the owner doc. When `session-flow` is installed the step now defers to
  `/session-flow:handoff`, which owns the format. Without it, this skill owns the fallback shape, so
  the step states it directly. The note must stand on its own: what shipped, the decisions made and
  why, the approaches tried and ruled out, the files modified, anything already applied that must
  not be repeated, and the ordered remainder. A phase boundary adds two more items, the
  sanity-check evidence and the next-phase pointer. The fallback is unchanged in substance; what
  changed is that it is now stated as this skill's own contract rather than as a copy of another
  plugin's section names.

## [0.9.1]

### Changed

- `/implementation:implement` now makes its existing project-policy precedence explicit across the
  central cadence and its feature and bugfix mode contexts: TDD remains the fallback when the
  consumer is silent, while a testing-cadence instruction in the consumer's `CLAUDE.md` or rules
  overrides the fallback. The README documents a concrete tests-after opt-out; no user-scoped
  `userConfig` option was added. Closes #406.

## [0.9.0]

### Added

- **`implement-dispatch` gains an optional `--wave-cap <N>` argument that overrides the internal 3–5
  concurrent-wave default (`#573`).** The parameter is the single enforcement point for a
  caller-configured concurrency ceiling: passed, it caps concurrent dispatch waves at `N`; omitted, the
  internal 3–5 default stands, so existing callers are unaffected. `/work-items:work` threads its
  `work_dispatch_concurrency_cap` here (and passes nothing when the key is unset), wiring the
  previously-inert config to real enforcement. A fractional argument is floored to whole waves and a
  value below 1 is treated as 1, since a wave is discrete.

## [0.8.0]

### Added

- **`implement-dispatch`'s brief-composition step now covers worker-side worktree provisioning for the
  autonomous lane (`#572`).** When provisioning is worker-side, in the autonomous work-lane where the
  orchestrator cannot invoke `/source-control:worktree create` without transitioning its own session,
  the brief makes materializing the isolated worktree the worker's first step (the non-entering
  creation command, or a plain `git worktree add`, worked via `git -C` without entering), and instructs
  the worker to bring the branch current with the default branch, commit, push, and return the
  worktree path + branch so the orchestrator can open the PR against the pushed branch. The
  interactive default, where the brief supplies a pre-existing worktree path, is unchanged.

## [0.7.8]

### Changed

- `implement-dispatch`'s fresh-context verifier before marking a phase `[DONE]` (`skills/implement-dispatch/SKILL.md`)
  now prefers a cross-vendor advisor when one is installed (e.g. the OpenAI Codex plugin, invoked per its own docs), with the fresh-context same-vendor verifier sub-agent as the stated fallback,
  presence-gated per the seam-phrasing convention.

## [0.7.7]

### Changed

- `implement-dispatch`'s "Compose the brief" step (`skills/implement-dispatch/SKILL.md`) now front-loads
  CI-hygiene and early-push clauses alongside the existing worktree-cwd clause: no issue-number back-references
  in code comments (the `comment-hygiene` check flags them; `TODO(#issue)` is the sanctioned exception);
  any new regular file with a shebang (never a `120000` symlink, since `git update-index --chmod=+x` fails on
  one) must be marked executable on both the worktree and the index, in order: `chmod +x <path>`, then
  `git add <path>` to stage it (a not-yet-tracked path fails `git update-index --chmod=+x` outright), then
  `git update-index --chmod=+x <path>` to force the index mode explicitly, since a plain `git add` alone
  can't be trusted to carry an executable bit across every platform/filesystem (the `exec-bit` check flags
  a tracked shebang file recorded non-executable); and commit and push as early as practical, before the
  CI-poll tail, so a mid-flight worker session-limit death never orphans unpushed work. That early commit
  is a source-only checkpoint; the phase-boundary plan-mark commit (`/implementation:implement` Step 4 item
  4) still runs separately, orchestrator-side, once the phase's acceptance criteria are verified. That is
  a scoped exception to inline mode's combined source+marks commit, noted in "Phase boundaries." PR creation stays
  out of every worker brief; it belongs to the orchestrator's post-verification flow (Step 5), invoked only
  after every worker return is verified and the build/test gate passes. Reinforced as Gotchas-section
  reminders, matching the worktree-cwd clause's existing pattern. Closes #819, where fresh dispatched
  workers repeatedly learned these same PR-contract constraints via red CI instead of the brief.

## [0.7.6]

### Changed

- Skills with `!` dynamic-context injections now declare `shell: bash` explicitly, per
  the pinned precompute convention. Bash-only pipelines must not fall through to a
  PowerShell host.

## [0.7.5]

### Changed

- Documentation-only: the License section now states the plugin's own MIT
  license inline and no longer points at a `LICENSE` file at the repository
  root, which an installed consumer running from the isolated plugin cache
  cannot reach. No behavior change.

## [0.7.4]

### Changed

- `implement-dispatch`'s "Compose the brief" step (`skills/implement-dispatch/SKILL.md`) now requires
  a worktree-cwd clause whenever a worker edits in a dedicated worktree: the brief must give the
  worktree's absolute path and instruct the worker to never rely on the shell's working directory
  persisting across separate tool calls, anchoring every command that touches the worktree (file
  edits and git operations alike: `status`, `add`, `commit`, `diff`, `log`) with
  `git -C <worktree-path>` (or a re-`cd` per call) rather than a one-time `cd`, since cwd can drift
  between a read and the next write and silently risks committing into the wrong checkout. Reinforced
  as a Gotchas-section reminder. Closes the correctness gap behind #566, where a dispatched worker's
  edits landed in the canonical checkout instead of its assigned out-of-tree worktree.

## [0.7.3]

### Changed

- Stack-qualified the `implement` skill's optional-collaborator references: the mode contexts
  (`skills/implement/context/feature.md`, `bugfix.md`, `refactor.md`) retain their `dotnet-*`
  marketplace-skill names and `## Marketplace plugin skills (invoke only when installed)` presence
  gate, and each now opens with a lead-in that frames those skills as .NET-ecosystem forward
  references, invoked only when your stack is .NET and the plugin is installed, with an explicit
  fallback to the project's own tooling otherwise, so a non-.NET consumer keeps the generic path
  first-class rather than being handed a dead list. Matches the conforming `testing` (#491) and
  `verification` (#526) pattern per the ratified #412 disposition governing #405. No reference
  removal; every reference stays optional and installed-gated.

## [0.7.2]

### Changed

- Layer-vocabulary agnosticism: the `implement` skill's cross-layer guidance
  (`skills/implement/SKILL.md` "Dependency direction" and
  `skills/implement/context/feature.md` step 3) no longer bakes the .NET/Clean-Architecture
  layer names (Core/Domain/Application/Infrastructure) as a universal execution order. The
  principle is restated as dependency direction: implement depended-upon components before
  their dependents, respecting the project's own dependency direction. The layer names
  are demoted to a clearly-marked ".NET, for example" illustration, per the
  `docs/PLUGIN-PHILOSOPHY.md` design boundary.

## [0.7.1]

### Fixed

- Branch-naming grammar in `/implementation:implement` Step 1 and its gotchas no longer presents
  `<type>/<description>` as the mandated form; it now defers to the consuming project's branch-naming
  convention (its `CLAUDE.md` / `AGENTS.md` / rules) and frames `<type>/<description>` as a common default, mirroring
  the commit-message convention deferral. The branch-check eval is reframed to accept any convention-
  compliant branch name rather than a single hardcoded grammar.

## [0.7.0]

### Changed

- Adopt topic-docs contract 2.0.0 (visibility semantics): `reference/topic-docs.md` ties the
  phase-commit rule to the contract's visibility guarantee, where isolated contexts see the contract
  slice as committed state only, and states the by-value return rule for dispatched workers.

## [0.6.2]

### Changed

- References to the renamed `/planning:plan` skill (was `/planning:architect`, planning 0.13.0 breaking rename) retargeted. Version bumped so existing installs receive the rewritten prompts.

## [0.6.1]

### Changed

- References to the renamed `/toolchain:build` skill now invoke `/toolchain:check` (toolchain 0.2.0 breaking rename). Version bumped so existing installs pick up the rewritten prompts.

## [0.6.0]

### Changed: nine skills extracted into three new plugins (migration required to retain them)

**The `implementation` plugin is now two skills: `/implementation:implement` and
`/implementation:implement-dispatch`.** The other nine skills moved out into three new plugins.
Consumers who relied on any moved skill MUST install the new plugin that now owns it to keep the
capability. There is no renames-map path for extracted skills:

- **`build`, `lint`, `setup` → the new `toolchain` plugin** (skill names unchanged):
  `/toolchain:build`, `/toolchain:lint`, `/toolchain:setup`. The `reference/resolution-ladder.md` and
  the `reference/ecosystems/` portable defaults moved with them.
- **`test-plan`, `test-write`, `test-e2e`, `test-diagnose` → the new `testing` plugin, renamed:**
  `/testing:plan`, `/testing:write`, `/testing:e2e`, `/testing:diagnose`.
- **`verify-changes`, `verify-improvement` → the new `verification` plugin, renamed:**
  `/verification:confirm`, `/verification:measure`.

This split is **presence-gated graceful degradation, NOT a hard dependency.**
`/implementation:implement` and `/implementation:implement-dispatch` still run their cadence when a
companion plugin is absent, falling back to the project's own build/test command and to self-verifying
the outcome against the plan/intent, and prefer the companion skill (`/toolchain:build`,
`/verification:confirm`, `/testing:*`) when it is installed. To restore the full former surface, install
`toolchain`, `testing`, and/or `verification`.

### Changed

- **Cross-plugin references rewritten to the new namespaces and presence-gated.** Every in-skill reference to a
  moved skill now names its new plugin (`/toolchain:*`, `/testing:*`, `/verification:*`); active
  invocations are gated with a graceful fallback, and relationship prose that called the moved skills
  "siblings" is reframed to "companion skills in separate plugins."
- **`reference/topic-docs.md` trimmed** to the artifacts these two skills write: `PLAN.md` progress
  marks, the `DEVIATIONS.md` log, the status summary, and handoff notes. Verification manifests and
  baselines are now the `verification` plugin's, bound in its own `reference/topic-docs.md`.

## [0.5.0]

### Added

- **Optional `tool-pin` version-drift warning in `/lint`.** The ecosystem-commands contract gains an
  optional `tool-pin` key (pinned tool versions keyed by tool name; contract 1.1.0): when the resolved
  config pins a tool version, `/lint` warns if the installed version drifts from the pin (a pin
  typically mirrors the consumer's own CI pin). Inert when absent. No pin, no check.
- **`/implement` over-correction trap logs to the session retro.** When the Step 3.5 over-correction
  guard fires, document it in the session's retro, surfaced to `/session-flow:retro` when the
  `session-flow` plugin is installed; otherwise noted in the completion summary.

## [0.4.0]

### Changed

- **Consume the topic-docs convention** (`docs/conventions/topic-docs/README.md`). Artifact placement
  follows document nature across two tiers, bound for this plugin in the shared
  `reference/topic-docs.md`: `PLAN.md` progress marks and the `DEVIATIONS.md` log are contract-tier
  (`docs/topics/<slug>/`, committed on the task branch and pruned before merge, or else the memory tier
  under `contract_tier: local`); baselines, raw captures, and the status summary are memory-tier
  (self-ignoring `.work/<slug>/`); fallback handoff notes land in the memory tier's `.work/handoffs/`
  home owned by `session-flow`. Placement resolves through the contract's resolution order (concern
  file `.claude/topic-docs.yaml` first) with its runtime guards: `git check-ignore` on the session's
  first contract-slice write, and a first-per-session self-ignore check scoped to the resolved memory
  root; no edits to the consumer's root `.gitignore`.
- **`/implement` Step 4 phase commits carry plan + source together.** With the plan tracked on the
  task branch, "commit the plan changes alongside the phase's source-code changes in a single commit"
  is now literal git behavior: one commit, one story. Memory-tier files never enter the commit.
- **`/verify-changes` evidence directory renamed `verify/` → `verification/`.** The distilled,
  `verified_at_sha`-keyed manifest is contract-tier at `docs/topics/<slug>/verification/` and meets
  the contract's redaction bar (no raw captures, machine-local paths, usernames, or credentials);
  raw captures stay in `.work/<slug>/scratch/`. The skill's evals assert the migrated locations.
- **`/verify-improvement` baselines are memory-tier** at `.work/<slug>/baselines/`. They are
  machine-bound measurements, never committed, no longer beside the plan artifact (contract-tier at
  `docs/topics/<slug>/PLAN.md`); the comparison summary surfaces in the plan and the PR body.

### Added

- **`reference/topic-docs.md`**, the plugin's **deltas-only** binding to the topic-docs contract:
  its per-artifact tier table and the `DEVIATIONS.md` pin and phase-commit rule. The contract owns
  the resolution order, slug spec, and runtime guards. All consuming skills reference this one
  document.
- **`/implementation:setup` offers the `.claude/topic-docs.yaml` concern file**, one question
  (`contract_tier: branch` recommended), offering and preserving every schema key (`contract_dir`,
  `memory_dir`, `contract_tier`, `vault_backend`), conflict-checked with `git check-ignore -v` on
  the chosen contract root before writing, and only when the chosen tier is `branch` (local mode has
  no committed tier to guard); never edits the consumer's root `.gitignore`.

### Removed

- **`notes_dir` userConfig option and the `.claude/notes/<slug>/` layout.** Retired outright: no
  compatibility layer, no dual-read window, no migration tooling. Move residual content manually.

## [0.3.0]

### Added

- **Rich-form evals for five skills.** `evals/evals.json` ships for `implement`, `implement-dispatch`,
  `build`, `lint`, and `setup`. The skills' judgment-bearing contracts (mode/orchestration routing,
  divergence and scope-fence guardrails, skip-not-FAIL and consumer-config-precedence behavior, and the
  config-writer's interview/write-scope discipline) are now covered by objectively-verifiable cases,
  modeled on the `bug-report` rich-form exemplar and validated against
  `plugins/skill-quality/reference/evals.schema.json`. Evals are a shipped component, so this minor bump
  is their delivery vehicle; no behavioral change to the skills themselves.

## [0.2.0]

### Changed

- **Consume the ecosystem-commands contract.** The two divergent per-ecosystem reference tables
  (`skills/build/reference/ecosystem-config.md` and `skills/lint/reference/ecosystem-config.md`) are
  replaced by ONE bundled, schema-conformant set of portable-default files at
  `reference/ecosystems/<ecosystem>.yaml`, validated against the contract's `ecosystem.schema.json`
  (`docs/conventions/ecosystem-commands/README.md`). Both `/build` and `/lint` now read the one
  location.
- **Ladder resolution in `/build` and `/lint`.** Each ecosystem's command surface resolves through the
  contract's four-rung ladder (shared doc: `reference/resolution-ladder.md`): consumer
  `.claude/ecosystems/<ecosystem>.yaml` (additive over a `~/.claude/ecosystems/` user-global base and a
  `.local.yaml` overlay) → inference → ask → bundled portable defaults. A malformed consumer file warns
  and degrades to inference, never a hard stop. Bundled defaults are the rung-4 fallback only, never
  written into a consumer repo outside setup or a persisted inference.
- **Unified command keys.** The old build-table `lint-cmd` and lint-table `check-cmd` were the same
  verb; they collapse to the contract's `check-cmd`. Command keys are now `build-cmd`, `test-cmd`,
  `check-cmd`, `fix-cmd`.

### Added

- **`/implementation:setup`**, a re-runnable skill that interviews, infers, and writes the consuming
  repo's tracked `.claude/ecosystems/*.yaml`, the ladder's writer for the infer/ask rungs.

### Design decisions (from the wave-2 design gate; recorded, not reopened)

- **Data unified, scope preserved.** Unifying the tables into one 8-ecosystem set would have pulled the
  lint-only `yaml` and `cross-cutting` surfaces into `/build`, and `cross-cutting`'s `**` glob matches
  every change. Per the contract's canonical-verb-vs-context-binding split, the *data* is unified while
  each skill keeps its *scope* (binding is per-surface): `/build` covers
  dotnet/python/typescript/bash/powershell/markdown; `yaml` and `cross-cutting` remain `/lint`-only.
- **Reconciled divergences.** Where the two old tables disagreed, the contract's worked examples are the
  authority: dropped the lint-table's `$REPO_ROOT/`-prefixed dotnet command in favor of the contract's
  `<solution-or-project-file>` form (the running skill resolves absolute paths).
- **Config home is concern-named** `.claude/ecosystems/` (a recorded precedent-extension of the
  extensibility contract's interface, since more than one plugin consumes it). No new `userConfig` knob.
  The path is conventional, not declared. Task-runner deferred. Command values stay opaque strings.

## [0.1.0]

- Initial release of ten skills: `implement`, `implement-dispatch`, `build`, `lint`, `test-write`,
  `test-plan`, `test-diagnose`, `test-e2e`, `verify-changes`, `verify-improvement`.
