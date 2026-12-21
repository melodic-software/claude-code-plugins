---
description: "Inline code changes with validation: TDD, build/test check, green commits, route to planning if approach breaks. Use when about to write code, refactor, fix a bug, rewrite, migrate, port, change config, or execute/apply an approved plan ('implement this', 'fix this bug', 'make this change'). Not for workers: /implementation:implement-dispatch."
argument-hint: "[feature|fix|refactor|replace|config] [task]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: implement
  summary: Execute approved plans with TDD, incremental validation, and green commits
---

# Implement

**Arguments.** `[feature|fix|refactor|replace|config] [task]`. e.g., `/implementation:implement fix login-bug`, `/implementation:implement replace legacy-parser`

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit docs/conventions/gather-block/block.md, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Current branch, `git branch --show-current`
- Working tree status (empty = clean), `git status --porcelain | head -20`
- Recent commits, `git log --oneline -5`
- Uncommitted changes, `git diff --stat HEAD | tail -1`

## Purpose

Execute plans and code changes incrementally with continuous validation, green checkpoints, and early divergence detection. Interactively with task tools, track Steps 0-5 in the task list; otherwise in replies and the plan's step boxes, never stopping for want of those tools. Keep durable progress only in `<memory_dir>/<slug>/PLAN.md` (default `.work/`, never committed) and handoffs in `<memory_dir>/handoffs/` ([`${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`](${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md)).

## Step 0: Detect Execution Mode

Fix/config modes keep strict scope (simplest surgical edit, no extra features/abstractions/cleanup) unless `integration_posture` resolves `day-one` (Settings); a feature follows `integration_posture`; a refactor keeps plan scope, behavior unchanged. Validate and narrow external inputs at boundaries, then trust those types ([overeagerness](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#overeagerness)).

Use `$ARGUMENTS` mode (`feature`, `fix`, `refactor`, `replace`, `config`) if passed; else infer from context (ask if ambiguous):

| Signal | Mode | Context file (read before editing) |
|---|---|---|
| Approved plan exists | **Feature** | [context/feature.md](context/feature.md) |
| Bug report, error diagnosis, "fix" | **Bugfix** | [context/bugfix.md](context/bugfix.md) |
| "refactor", "rename", "reorganize" | **Refactor** | [context/refactor.md](context/refactor.md) |
| "rewrite", "migrate", "port", "replace X with Y" | **Replace** | [context/replace.md](context/replace.md) |
| Docs, config, YAML, markdown | **Config** | None (still verify via `/verification:confirm` (if enabled), else project build/test/lint) |

**Settings.** Resolve per [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md) (default < `${user_config.<key>}`, unexpanded = unset < `docs/conventions/implementation.yaml` under git-root rule; an invalid value is named and its layer dropped, never falling to a lower layer). Report one line per key with supplying layer:

- **`code_writing`** (`inline` | `dispatch`, default `inline`, user `${user_config.code_writing}`): with an approved plan, if it routes phases to workers, `code_writing` resolves `dispatch`, or the run is autonomous and any phase is security-surface or routed `frontier` or the session model is below `implementation:implementer`'s binding, run Step 1 then invoke `/implementation:implement-dispatch` via Skill tool. Without an approved plan, stay inline and note that in the report line.
- **`integration_posture`** (`by-kind` | `day-one` | `minimal`, default `by-kind`, user `${user_config.integration_posture}`): with an approved plan, skip resolution and report `integration_posture: plan governs`. Without one: `by-kind` = day-one redesign for Feature, minimal for Fix/Config; `day-one` = day-one redesign for Feature/Fix/Config (move, rename, merge, or split existing code in touched files instead of adding a branch or flag beside it, leaving unrelated behavior unchanged); `minimal` = surgical scope. Refactor always keeps plan scope with behavior unchanged. On conflicting mode signals with no explicit mode: ask interactively; non-interactively take `minimal` and log it in `<memory_dir>/<slug>/DEVIATIONS.md`.
- **`refactor_compat`** (user `${user_config.refactor_compat}`): resolved in [context/refactor.md](context/refactor.md).

## Step 1: Prerequisite Check

Verify before editing:

- **Plan:** use approved plan if present. Without one, quick-to-review/cheap-to-retry diffs may proceed (route back if scope grows); for public/shared types/contracts, module boundaries or cross-cutting scope, stop before editing: point to `/planning:interview` (if enabled) (else list open contract questions).
- **Plan ready:** with a `PLAN.md`, run `/planning:plan ready <PLAN.md>` (if enabled) via Skill before editing; on non-zero exit, stop, list `failing=` criteria, and route to `/planning:plan` (if enabled) without editing. Without the planning plugin, note it could not run and confirm approval (no-plan skips this).
- **Branch:** on the default branch when the repo expects feature branches, create one per repo convention (`git checkout -b <branch>` or `/source-control:worktree` (if enabled)).
- **Clean tree & current base:** flag unrelated dirty changes; fetch and integrate base (merge/rebase per repo) before first build/test (no remote or fetch fails: note once, continue).
- **Paved paths & review criteria:** read `paved-path` rows of `docs/standards/README.md` (or `standards_dir` in `docs/conventions/standards.yaml`) matching touched concerns and follow them (replacements go to `/discipline:reuse-or-replace` (if enabled), else note in summary). Read matching rows from `docs/review/README.md` at the resolution root ([Resolution ladder](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/standards/README.md#resolution-ladder)). Read [context/gotchas.md](context/gotchas.md) before the first edit and at any stall point; record a new failure pattern in `<memory_dir>/<slug>/` as one lesson per file (what happens / why bad / how to avoid), read that slice in later sessions, and never edit this plugin's `context/gotchas.md` from a consuming repository.

## Step 2: Execute with Incremental Validation

Validate after each logical block, building dependencies before dependents:

1. **One logical block.** Before declaring/changing a type (a record, union, parse result, or field type), first `Read` [`${CLAUDE_PLUGIN_ROOT}/reference/type-discipline.md`](${CLAUDE_PLUGIN_ROOT}/reference/type-discipline.md), decide per its matching row, and apply language idioms below. **Before writing any code that runs at runtime** (service, handler, worker, CLI, hook, or script), first `Read` [`${CLAUDE_PLUGIN_ROOT}/reference/observability.md`](${CLAUDE_PLUGIN_ROOT}/reference/observability.md) and follow it for logging, telemetry, and error handling.
2. **Build check.** Invoke `/toolchain:check` (if enabled) after each block (else project build/test command). Non-interactively, tier: typecheck + touched tests per block, broader affected suite at phase boundaries and Step 5.
3. **Test (TDD by default).** Invoke `/tdd:principles` (if enabled) before the first test. Write one failing test at a time (observe red), implement smallest correct code (green; never hardcode/special-case/weaken assertions), refactor. Skip only for untestable wiring or a project-declared cadence (e.g., tests-after in `CLAUDE.md`/rules).
4. **Fewer-lines check.** Before a block is done, shrink it if identical behavior fits in fewer lines (keeps `day-one` reshaping).
5. **Commit checkpoint.** Commit green states (`git add <file>`, never `git add -A`/`.`). Only exception: a plan-declared `**Planned breakage:** <build|tests|lint> red until Phase <M> for <paths or test filter>: <reason>` span (record pre-span failures first; red commits only while every new failure stays inside declared paths/filter, noting the span in commit body; a failure outside it is real: handle it under "When to break the cadence", never widening the declaration).

**Language idioms (type decisions).** Before the first type decision in a language, locate the repo's idioms file via [`${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md`](${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md) (standards index row matching block files; never read another plugin's language page). Name it when followed; if none resolves, print `language idioms: none declared for <language>` (or `language idioms: unresolved tie for <language>: <candidates>` unattended) plus what was read, and proceed on neutral type rules. That line is required even when type rules alone settle the decision (or when describing a planned one): print it at the first type decision and repeat it verbatim in the final report.

**Multi-site step (3+ sites getting one change).** Invoke `/discipline:script-the-deterministic-work lever-check <block summary>` (if enabled); if unavailable, apply `deterministic` (edit follows from site text alone) and note that in one line. On `build-a-lever`: hand-edit site 1, diff lever vs hand edit until exact, verify idempotency (second run = no diff). Then apply unit by unit under `per_unit_check` (`pilot` | `every`, default `pilot`, user `${user_config.per_unit_check}`, resolved per `${CLAUDE_PLUGIN_ROOT}/reference/config.md` and reported in one line): `pilot` validates a small batch first (build check + covering tests, fixing until green), then applies to the rest and runs one check over all before the commit (on failure, route to "When to break the cadence", never blindly re-run the set; [best-practices](https://code.claude.com/docs/en/best-practices#run-claude-from-a-script)); `every` checks build and affected tests after each unit, moving on only once green.

**Revert non-moving units.** If a block meant to change a failing check leaves it unchanged, revert to the last green commit (or planned-breakage span start) before the next hypothesis. In multi-layer phases, build and verify an end-to-end integration slice first.

### When to break the cadence

- **Build fails:** fix now.
- **Unexpected test failure:** check for a flawed approach.
- **Scope creep:** stop and invoke `/planning:plan review` (if enabled).
- **Technical question mid-implementation:** invoke `/discovery:research` (if enabled) via Skill tool (else disciplined multi-source research).
- **Too-big-and-foggy:** stop and tell the user to run `/planning:interview` (if enabled) (escalates to `/planning:wayfind` (if enabled) when direction is undecided; else list open questions, noting `planning` would interview them); never auto-switch.

### Commit discipline

- Order: deletions before dependent edits; failing test before fix (unless tests-after); baseline before measured change; scaffold before feature.
- Separate structural (rename/extract) from behavioral commits; commit before simplify passes.
- Fix lint/type findings, never suppress (except proven false positives with rule id + reason, unless project rules override). Follow the project's commit-message convention.

## Step 3: Divergence Detection

Plans are hypotheses. At the first divergence signal (approach-breaking build error, surprising API behavior, blown complexity, workaround, missed edge case, better option), stop and read [context/divergence.md](context/divergence.md) for the Minor/Moderate/Major ladder, non-interactive fork, and `DEVIATIONS.md`.

## Step 3.5: Scope-fence drift detector (run at every decision boundary)

At each phase boundary, worker return, or before proposing any action not literally in the plan's work items, classify before announcing:

| Category | Definition | Action |
|---|---|---|
| **Plan work-item** | Literally in plan work items | Execute; report at boundary |
| **Plan-tagged fallback / execution-shape** | Pre-tagged contingency or shape | Fallback: `AskUserQuestion` (confirm/override/drop). Pre-approved shape: execute |
| **Invented mid-implement** | Not in plan (agent return, anomaly, discovery) | Stop. Classify (`briefed-via-other-phase`/`plan-fallback`/`pure-invention`/`scope-expansion`). Surface separately via `AskUserQuestion` |

Worker `discoveries:` are findings (grade via Step 3; log as `discovery`/`plan-confirmed` in `DEVIATIONS.md`), not proposed actions. Non-interactively, never ask or do invented items; log them as `human-decision` for Step 5 fold-back.

Never batch invented actions with plan items. If the user pushes back on ≥2 proposed actions, never silently drop all; ask via `AskUserQuestion` ("All N", "Only invented items", or "Specific items: `<by category>`"). Log any trap fire to `/session-flow:retro` (if enabled) or completion summary.

## Step 4: Task Tracking and Phase-Boundary Handoff

For 3+ steps interactively with task tools, track logical blocks in the task list (done after tests pass; unfinished as `skip: <reason>`, never removed); otherwise carry those marks in the plan's step boxes.

### Phase-boundary discipline (the durable layer)

At every phase boundary (including the final or only phase of a plan) and mid-phase pause, read and run [`${CLAUDE_SKILL_DIR}/context/phase-boundary.md`](context/phase-boundary.md) (and [`${CLAUDE_SKILL_DIR}/context/phase-review.md`](context/phase-review.md) for `Review:`-tagged phases). Pass `<plugin-root>` = `${CLAUDE_PLUGIN_ROOT}` and `verify_mechanical_phases` user layer = `${user_config.verify_mechanical_phases}` (unexpanded = unset).

## Step 5: Completion and Handoff

1. **Final build & all affected tests:** invoke `/toolchain:check` (if enabled) (else project build/test). Always green (planned-breakage spans never cover completed work).
2. **Advisory mutation run:** once committed, invoke `/mutation-testing:audit --persist-findings` (if enabled) with no scope override. Advisory (never blocks): report score, survivor count, and findings path (or refusal reason) and continue; stop only if it could not restore tracked source. If disabled, run nothing and note once that `mutation-testing` would check fault detection. Suggest `/mutation-testing:seed-faults` (if enabled) for hand-written faults without running it.
3. **Completion verification:** resolve `verification` once per run (if Step 4 did not already) via `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin implementation --skill implement --file docs/conventions/implementation.yaml` and `verify_mechanical_phases` (default `false`, user `${user_config.verify_mechanical_phases}`, repo `docs/conventions/implementation.yaml` per [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md)), and report both lines ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md)): `strict` resolves `verify_mechanical_phases` `true`; `light` and `off` dispatch no verifier (per-phase or at completion), never verify inline in its place, and write `verification: skipped (<level>)` in the plan mark and completion reply unless `verify_mechanical_phases` resolved `true`, which keeps the verifier on every phase and at completion. Otherwise, once before the pre-PR handoff, have an agent that did not produce the changes judge the work: a fresh-context verifier handed, as binary criteria, the acceptance criteria of every phase without a per-phase fresh-context verdict (Step 4 item 1; self-review does not count) plus the Brief's outcome criteria, and the `<from>..HEAD` diff (`<from>` per `/implementation:implement-dispatch` Phase boundaries), rationale withheld, or the cross-vendor option `/verification:confirm` (if enabled) names. Record its verdict against the head SHA; a later source commit voids it. Skip when per-phase fresh-context verdicts cover every phase with no source commit after them, or when `/implementation:implement-dispatch` already ran it on this head.
4. **Deviation fold-back:** if `DEVIATIONS.md` exists, write dated pivot bullets into `PLAN.md` for every unresolved deviation/`human-decision` entry and repeat them in the handoff summary.
5. **Pre-PR handoff (preserve order):** invoke `/session-flow:workflow pre-pr` (if enabled) (else project checklist). Order: remaining Test-stage checks -> review (`/review:quality-gate` (if enabled)) -> outcome verification once diff is final (`/verification:confirm <PLAN.md path>` (if enabled); if skipped, state why in summary/`DEVIATIONS.md`) -> PR (`/source-control:pull-request` (if enabled); never commit/push/PR unilaterally). Item 3's completion verifier covers post-phase orchestrator source commits before push.
6. **Completion reply:** summarize what now exists, repeat every `language idioms:` line from Step 2/workers and the `verification` resolution line (including `verification: skipped (<level>)` when `light` or `off` skipped verification), then labeled sections **Choices made** (each call you built on, with reason) and **Open decisions** last (each decision still the user's with recommendation, or `No open decisions.`).

## Next

- Coverage not yet planned: `/testing:plan`.
- New tests unchecked: `/testing:audit`.
- Mutation survivors persisted: `/testing:write`.
- Runtime-affecting change: `/testing:run-e2e`.
- Tests planned, checked, and green: `/review:quality-gate`.

## Related

- Orchestrated worker execution: `/implementation:implement-dispatch`.
- Major divergence / replan: `/planning:plan`.
- Build/test checks: `/toolchain:check`.
- TDD guidance: `/tdd:principles`.
- Outcome verification: `/verification:confirm`.
