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

**Arguments.** `[feature|fix|refactor|replace|config] [task]`. e.g., `/implementation:implement`, `/implementation:implement feature`, `/implementation:implement fix login-bug`, `/implementation:implement refactor`, `/implementation:implement replace legacy-parser`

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

Execute approved plans and code changes incrementally with continuous validation, green checkpoints, and early divergence detection. In an interactive session with task tools present, track Steps 0-5 in its task list; otherwise track them in replies and the plan's step boxes, and never stop for want of those tools. Keep durable progress only in `<memory_dir>/<slug>/PLAN.md` (default `.work/`, never committed) and handoffs in `<memory_dir>/handoffs/` ([`${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`](${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md)).

## Step 0: Detect Execution Mode

In fix/config modes, hold strict scope discipline (simplest working surgical edit, no extra features/abstractions/cleanup) unless `integration_posture` resolves `day-one` (see Settings); a feature follows `integration_posture`; a refactor keeps plan scope with behavior unchanged. Validate and narrow external inputs at data boundaries, then rely on those types ([overeagerness](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#overeagerness)).

Use `$ARGUMENTS` mode (`feature`, `fix`, `refactor`, `replace`, `config`) if passed; else infer from context (ask if ambiguous):

| Signal | Mode | Context file (read before editing) |
|---|---|---|
| Approved plan exists | **Feature** | [context/feature.md](context/feature.md) |
| Bug report, error diagnosis, "fix" | **Bugfix** | [context/bugfix.md](context/bugfix.md) |
| "refactor", "rename", "reorganize" | **Refactor** | [context/refactor.md](context/refactor.md) |
| "rewrite", "migrate", "port", "replace X with Y" | **Replace** | [context/replace.md](context/replace.md) |
| Docs, config, YAML, markdown | **Config** | None (still verify via `/verification:confirm` (if enabled), else project build/test/lint) |

**Settings.** Resolve per [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md) (default < `${user_config.<key>}` where unexpanded = unset < `docs/conventions/implementation.yaml` under git-root rule; invalid value names file/option, key, value and drops that layer -> valid higher layer wins, else default, never lower layer). Report one line per resolved key with supplying layer:

- **`code_writing`** (`inline` | `dispatch`, default `inline`, user `${user_config.code_writing}`): if the plan routes phases to workers or `code_writing` resolves `dispatch` (with an approved plan), run Step 1 first then invoke `/implementation:implement-dispatch` via Skill tool. Without an approved plan, stay inline and note that in the report line.
- **`integration_posture`** (`by-kind` | `day-one` | `minimal`, default `by-kind`, user `${user_config.integration_posture}`): with an approved plan, skip resolution and report `integration_posture: plan governs`. Without one: `by-kind` = day-one redesign for Feature, minimal for Fix/Config, plan scope for Refactor; `day-one` = day-one redesign for Feature/Fix/Config (move, rename, merge, or split existing code in touched files instead of adding a branch or flag beside it, without changing unrelated behavior); `minimal` = surgical scope. Refactor always keeps plan scope with behavior unchanged under every value. On conflicting mode signals with no explicit mode: ask interactively; non-interactively take `minimal` and log a `DEVIATIONS.md` entry in `<memory_dir>/<slug>/`.
- **`refactor_compat`** (user `${user_config.refactor_compat}`): resolved in [context/refactor.md](context/refactor.md).

## Step 1: Prerequisite Check

Verify before editing:

- **Plan:** use approved plan if present. Without one, quick-to-review/cheap-to-retry diffs may proceed (stop and route back if scope grows); changes adding types, public contracts, module boundaries, or cross-cutting scope suggest `/planning:interview` (if enabled) (hands off to `/planning:plan` (if enabled), else available interview/plan skill) first.
- **Plan ready:** with a `PLAN.md`, run `/planning:plan ready <PLAN.md>` (if enabled) via Skill before editing; on non-zero exit, stop, list `failing=` criteria, and route to `/planning:plan` (if enabled) without editing. Without planning plugin, note it could not run and confirm approval first (no-plan skips this).
- **Branch:** on default branch (`main`/`master`) when repo expects feature branches, stop and create one per repo convention (`git checkout -b <branch>` or `/source-control:worktree` (if enabled)).
- **Clean tree & current base:** flag unrelated dirty changes; fetch and integrate base (merge/rebase per repo unless forbidden) before first build/test (if no remote/fetch fails, note once and continue).
- **Paved paths & review criteria:** check `docs/standards/README.md` (or `standards_dir` in `docs/conventions/standards.yaml`) for a `paved-path` row and read only entries matching touched concerns (follow them; replacements hand off to `/discipline:reuse-or-replace` (if enabled), else note in summary). Read matching rows from `docs/review/README.md` at the resolution root ([Resolution ladder](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/standards/README.md#resolution-ladder)). Read [context/gotchas.md](context/gotchas.md) before the first edit and at any stall point; when a new failure pattern bites, record it in `<memory_dir>/<slug>/` as one lesson per file (what happens / why it is bad / how to avoid), consult that slice at the start of later sessions, and never edit this plugin's own `context/gotchas.md` from a consuming repository.

## Step 2: Execute with Incremental Validation

Validate after each logical block, implementing depended-upon components before dependents:

1. **One logical block.** Before declaring/changing a type (a record, union, parse result, or field type), first `Read` [`${CLAUDE_PLUGIN_ROOT}/reference/type-discipline.md`](${CLAUDE_PLUGIN_ROOT}/reference/type-discipline.md), make the decision its matching row names, and apply language idioms below. **Before writing any code that runs at runtime** (service, handler, worker, CLI, hook, or script), first `Read` [`${CLAUDE_PLUGIN_ROOT}/reference/observability.md`](${CLAUDE_PLUGIN_ROOT}/reference/observability.md) and write the block's logging, telemetry, and error handling by its rules.
2. **Build check.** Invoke `/toolchain:check` (if enabled) after each block (else project build/test command). Non-interactively, tier: typecheck + touched tests per block, broader affected suite at phase boundaries and Step 5.
3. **Test (TDD by default).** Invoke `/tdd:principles` (if enabled) before the first test. Write one failing test at a time (observe red), implement smallest correct code (green; never hardcode/special-case/weaken assertions), refactor. Skip only for untestable wiring or when project `CLAUDE.md`/rules declare another testing cadence (e.g., tests-after).
4. **Fewer-lines check.** Before counting a block done, shrink it if identical behavior fits in fewer lines (preserves `day-one` reshaping).
5. **Commit checkpoint.** Commit green states (`git add <file>`, never `git add -A`/`.`). Only exception: a plan-declared `**Planned breakage:** <build|tests|lint> red until Phase <M> for <paths or test filter>: <reason>` span (record pre-span failures first; red commits allowed only when every new failure stays inside declared paths/filter, noting the span in commit body; any failure outside the declaration is a real failure: stop and handle it under "When to break the cadence", and never widen the declaration to cover it).

**Language idioms (type decisions).** Before the first type decision in a language, locate the repo's idioms file via [`${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md`](${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md) (standards index row matching block files; never read another plugin's language page). Name it when followed; when none resolves, print `language idioms: none declared for <language>` (or `language idioms: unresolved tie for <language>: <candidates>` unattended) plus what was read, and proceed on neutral type rules. That line is required output even when the type rules alone settle the decision (and when describing the planned type decision): print it at the first type decision and repeat it verbatim in the final report.

**Multi-site step (3+ sites getting one change).** Invoke `/discipline:script-the-deterministic-work lever-check <block summary>` (if enabled); if unavailable, apply `deterministic` (edit follows from site text alone) and note that in one line. On `build-a-lever`: hand-edit site 1, diff lever vs hand edit until exact, verify idempotency (second run = no diff). Once the lever or hand edit is ready, apply unit by unit under `per_unit_check` (`pilot` | `every`, default `pilot`, user `${user_config.per_unit_check}`, resolved per `${CLAUDE_PLUGIN_ROOT}/reference/config.md` and reported in one line): `pilot` validates a small batch first (build check + covering tests, fixing until green), then applies to the remaining units and runs one check over all of them before the commit (if that check fails, route to "When to break the cadence" rather than re-running the whole set blindly; [best-practices](https://code.claude.com/docs/en/best-practices#run-claude-from-a-script)); `every` runs the build check and affected tests after each unit and moves to the next unit only once that check passes.

**Revert non-moving units.** If a block meant to fix/change a failing check leaves the check unchanged, revert the block to the last green commit (or planned-breakage span start) before trying the next hypothesis. In multi-layer phases, build and verify an end-to-end integration slice first.

### When to break the cadence

- **Build fails:** fix immediately.
- **Unexpected test failure:** investigate for flawed approach.
- **Scope creep:** stop and invoke `/planning:plan review` (if enabled).
- **Technical question mid-implementation:** invoke `/discovery:research` (if enabled) via Skill tool (else disciplined multi-source research).
- **Too-big-and-foggy:** stop and tell the user to run `/planning:interview` (if enabled) (which escalates to `/planning:wayfind` (if enabled) when direction is undecided; else list open questions and note `planning` plugin would interview them); never auto-switch.

### Commit discipline

- Order: deletions before dependent edits; failing-test commit before fix commit (unless tests-after); baseline commit before measured change; scaffold commit before feature commit.
- Separate structural (rename/extract) from behavioral commits; commit before simplify passes.
- Fix lint/type findings rather than suppressing (only proven false positives with rule id + reason, unless project rules override). Follow project commit-message convention.

## Step 3: Divergence Detection

Plans are hypotheses. At the first divergence signal (approach-breaking build error, unexpected API behavior, blown complexity, workaround, missed edge case, better option), stop coding and read [context/divergence.md](context/divergence.md) for the Minor/Moderate/Major ladder, non-interactive fork, and `DEVIATIONS.md`.

## Step 3.5: Scope-fence drift detector (run at every decision boundary)

At each phase boundary, worker return, or before proposing any action not literally in the plan's work items, classify before announcing:

| Category | Definition | Action |
|---|---|---|
| **Plan work-item** | Literally in plan work items | Execute; report at boundary |
| **Plan-tagged fallback / execution-shape** | Pre-tagged contingency or shape | Fallback: `AskUserQuestion` (confirm/override/drop). Pre-approved shape: execute |
| **Invented mid-implement** | Not in plan (agent return, anomaly, discovery) | Stop. Classify (`briefed-via-other-phase`/`plan-fallback`/`pure-invention`/`scope-expansion`). Surface separately via `AskUserQuestion` |

Worker `discoveries:` are findings (grade via Step 3 and log as `discovery`/`plan-confirmed` in `DEVIATIONS.md`), not proposed actions. Non-interactively: never ask and never do invented items; log as `human-decision` in `DEVIATIONS.md` for Step 5 fold-back.

Never batch invented actions with plan items. If the user pushes back on ≥2 proposed actions, do not silently drop all; ask via `AskUserQuestion` ("All N", "Only invented items", or "Specific items: `<by category>`"). Log any trap fire to `/session-flow:retro` (if enabled) or completion summary.

## Step 4: Task Tracking and Phase-Boundary Handoff

For 3+ steps in an interactive session with task tools present, track logical blocks in the harness task list (mark done after tests pass; list uncompleted blocks as `skip: <reason>`, never remove); without task tools or a human following, carry those marks in the plan's step boxes.

### Phase-boundary discipline (the durable layer)

At every phase boundary and mid-phase pause, read and run [`${CLAUDE_SKILL_DIR}/context/phase-boundary.md`](context/phase-boundary.md) (and [`${CLAUDE_SKILL_DIR}/context/phase-review.md`](context/phase-review.md) for `Review:`-tagged phases). Pass `<plugin-root>` = `${CLAUDE_PLUGIN_ROOT}` and `verify_mechanical_phases` user layer = `${user_config.verify_mechanical_phases}` (unexpanded = unset).

## Step 5: Completion and Handoff

1. **Final build & all affected tests:** invoke `/toolchain:check` (if enabled) (else project build/test). Always green (planned-breakage spans never cover completed work).
2. **Advisory mutation run:** once committed, invoke `/mutation-testing:audit --persist-findings` (if enabled) with no scope override. Advisory only (never blocks): report score, survivor count, and persisted findings path (or refusal reason) and continue; stop only if it reports it could not restore tracked source. If `mutation-testing` is disabled, run nothing, keep item as not run, and note once that `mutation-testing` would check fault detection. Suggest `/mutation-testing:seed-faults` (if enabled) for hand-written faults without running it.
3. **Completion verification:** once, before the pre-PR handoff, have an agent that did not produce the changes judge the work: a fresh-context verifier handed, as binary criteria, the acceptance criteria of every phase without a per-phase fresh-context verdict (Step 4 item 1; self-review does not count) plus the Brief's outcome criteria, and the diff those phases and any later source commits made, withholding your rationale, or the cross-vendor option `/verification:confirm` (if enabled) names. Record its verdict against the head SHA; a later source commit voids it. It runs under the same `verification` and `verify_mechanical_phases` resolution as Step 4 item 1, and not at all when per-phase fresh-context verdicts cover every phase and no source commit followed them, or when `/implementation:implement-dispatch` already ran its completion verifier on this head.
4. **Deviation fold-back:** if `DEVIATIONS.md` exists, write dated pivot bullets into `PLAN.md` for every unresolved deviation/`human-decision` entry and repeat them in the handoff summary.
5. **Pre-PR handoff (preserve order):** invoke `/session-flow:workflow pre-pr` (if enabled) (else project checklist). Order: remaining Test-stage checks -> review (`/review:quality-gate` (if enabled)) -> outcome verification once diff is final (`/verification:confirm <PLAN.md path>` (if enabled); if skipped, state why in summary/`DEVIATIONS.md`) -> PR (`/source-control:pull-request` (if enabled); never commit/push/PR unilaterally). Orchestrator post-phase source commits are covered by item 3's completion verifier before push.
6. **Completion reply:** summarize what now exists, repeat every `language idioms:` line from Step 2/workers, then two separate labeled sections: **Choices made** (each call you made and built on, with reason) and **Open decisions** last (every decision still the user's with recommendation, or `No open decisions.`).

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
