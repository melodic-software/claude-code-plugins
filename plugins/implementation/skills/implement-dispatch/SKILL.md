---
description: "Orchestrate a plan or work-item list via scope-fenced worker subagents (capped waves, direct-evidence verification, main-side build/test). Use when the plan routes phases to workers, code_writing is dispatch, or the user asks for workers ('dispatch to workers', 'run with subagents', 'in parallel'). Not for inline: /implementation:implement."
argument-hint: "[phase] [--unattended] [--items <path>] [--base <ref>] [--wave-cap <N>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: implement
  summary: Orchestrate worker subagents to execute an approved plan
---

# Implement dispatch

**Arguments.** `[phase] [--unattended] [--items <path>] [--base <ref>] [--wave-cap <N>]`. e.g., `/implementation:implement-dispatch phase-2 --wave-cap 3`

## Purpose

Orchestrated `/implementation:implement`: the main window dispatches scope-fenced workers and verifies returns against direct evidence instead of editing inline.

## Gates

- **One git writer per worktree, under either authority.** Under commit authority `worker`, rows sharing a worktree run sequentially regardless of `--wave-cap`. Concurrent rows in one worktree require `orchestrator` authority ([git-worktree](https://git-scm.com/docs/git-worktree#_description)).
- **Verify before accepting.** Promote each worker claim to direct evidence (diff, grep, file read). Never accept a worker's green claim as the build signal; run the build/test gate main-side (`/toolchain:check` (if enabled), else the project command).
- **Verify the run once at completion; per-phase verification is opt-in.** The build/test gate above checks every phase. By default the fresh-context `phase-verifier` runs once, at Completion (Phase boundaries), over the diff no per-phase verdict covers, post-phase orchestrator source commits included (docs-only exempt). Only a fresh-context verifier's verdict counts as per-phase coverage, never an orchestrator verdict from diff plus build/test signal. Per-phase verification is on for a phase when the plan tags it, or the whole plan, `Verify: per-phase`, or `verification` resolves `strict`, or `verify_mechanical_phases` resolves `true`; such a phase gets its own verifier before `[DONE]`. Under a `Verify: per-phase` tag alone, verify a mechanical, behavior-preserving phase from the diff plus the build/test signal and record that verdict against the head SHA; `strict` and `verify_mechanical_phases: true` send every phase to the verifier, mechanical ones included. Resolve `verification` once before the first boundary via `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin implementation --skill implement-dispatch` and report its line ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/verification-level.md)): `strict` forces `verify_mechanical_phases: true`; `light` and `off` skip every verifier, per-phase and completion, and write `verification: skipped (<level>)` in the plan mark and `DEVIATIONS.md` (never verifying inline in its place), unless `verify_mechanical_phases` resolved `true`, which overrides and keeps the verifiers.
- **Major divergence (fundamental assumption wrong) still STOPS even autonomously.** Park with a handoff; never improvise a new design.
- **An `INCONCLUSIVE` return is not a verdict.** Leave the phase (at Completion, the run) unmarked and re-dispatch one fresh verifier narrowed to the named gap. A second `INCONCLUSIVE` on the same criteria escalates like a divergence. Surface subagent results before the turn ends.

## When this skill applies (vs `/implementation:implement`)

- **Autonomous** (goal/loop harness, autonomous-ready plan, or explicit orchestration): honor the plan's routing table. Worker-routed phases dispatch; main-window phases run inline in the orchestrator. A worker pays for parallel independent phases, a phase large enough to repay a worker's start-up reading, or a model/effort route differing from the orchestrator's; an unrouted phase dispatches on those grounds, else runs inline. Security-surface and routed `frontier` phases always dispatch (Dispatch cadence step 2), as does any phase when the orchestrator's model is below `implementation:implementer`'s binding, and `code_writing: dispatch` dispatches every phase. An inline phase edits the run's worktree (an earlier worker's persisted worktree or the assigned worktree; never the default-branch checkout) by absolute path without entering it, only while no row is in flight there (orchestrator is its one writer), commits via `git -C <path>` (pushed per Commit authority), and runs the same build/test gate and Phase boundaries. With no such worktree yet, a run with any worker sends its first phase to a worker, whose worktree later phases reuse; a run with no worker phase edits the branch `/implementation:implement` Step 1 sets up.
- **Interactive:** worker-routed phases run here; inline-routed phases (or no routing table) go to `/implementation:implement` unless `code_writing` resolves `dispatch`.
- **`code_writing: dispatch`:** synthesize `implementation:implementer` worker rows for every main-session phase and dispatch in order, never running any inline. Report one line if invoked directly (e.g., `code_writing: dispatch (user option)`).

## Settings

Resolve each key once per run per [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md) and [`${CLAUDE_PLUGIN_ROOT}/schemas/implementation.schema.json`](${CLAUDE_PLUGIN_ROOT}/schemas/implementation.schema.json) (lowest-first: default, user option where literal `${user_config.*}` is unset, repo `<home>/implementation.yaml` or `docs/conventions/implementation.yaml` under the git-root rule; drop invalid layers without falling back). Report one line per key with supplying layer (e.g., `drain_cadence: batched (user option)`).

| Key | User option | Values (default marked or first) | Used in |
|---|---|---|---|
| `code_writing` | `${user_config.code_writing}` | `inline`, `dispatch` | When this skill applies |
| `drain_cadence` | `${user_config.drain_cadence}` | `on-arrival`, `batched` | Dispatch cadence step 2 |
| `competing_attempts` | `${user_config.competing_attempts}` | `suggest`, `off`, `auto` | Competing attempts |
| `competing_attempt_count` | `${user_config.competing_attempt_count}` | `3`, integer `2..5` | Competing attempts |
| `verify_mechanical_phases` | `${user_config.verify_mechanical_phases}` | `false`, `true` | Gates, Phase boundaries |
| `native_suggestions` | `${user_config.native_suggestions}` | `on`, `off` (default; `on` when an invalid layer is dropped and no valid higher layer is set) | Routing |

Floor exception: `verify_mechanical_phases` is `true` if any layer (user option, working-tree repo file, or `origin/HEAD:<home>/implementation.yaml`, else `docs/conventions/implementation.yaml`) sets `true`; report that layer or `default`.

## Boundary, the bundled `batch` skill

`/batch` (bundled, user-only; never model-invoked) plans and fans out an ad-hoc large change across independent worktrees ([reference/native-batch.md](reference/native-batch.md)). This skill executes an approved plan or item list with fences, direct-evidence verification, main-side build gates, and phase-verifier.

- **Lever check before fan-out:** before composing multi-unit rows or offering `/batch`, invoke `/discipline:script-the-deterministic-work lever-check <block summary>` (if enabled) on whether one lever pass covers all units; if unavailable, apply `deterministic` (each unit's edit follows from its text alone), noting it in one line. On `build-a-lever` with `one-pass: yes`, use one worker row that builds the lever, hand-edits one unit, diffs lever vs hand edit, verifies idempotency (second run = no diff), then runs it on all units (no `/batch` offer).

**Routing.** When `native_suggestions` resolves `off`, even under `--unattended`, the reply never contains `/batch` or mentions Routing, not even that an offer or step was skipped or why; the key's line is exactly `native_suggestions: off (<layer>)` (name a dropped invalid layer on a separate line). When `on` and no approved plan or item list exists for a large change splitting into independent units (one per module or file, even if each needs its own rewrite), act at the prerequisite check, before stopping or any brief: with `--unattended`, write `Withheld suggestion (unattended): /batch` instead of the offer and ask nothing (no question anywhere in the reply); otherwise offer it to the person: If /batch is available in your session (gate basis: [reference/native-batch.md](reference/native-batch.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run `/batch <instruction>` instead of or alongside this skill. Keep the offer conditional, since `/batch` may not resolve in this session.

## Arguments

- `--unattended` (anywhere): no human present; governs the `/batch` offer (Routing).
- `[phase]`: scopes to that phase (cannot combine with `--items`). Otherwise walk remaining phases in order, never dispatching a worker-routed phase past an incomplete earlier phase it depends on; in interactive `code_writing: inline`, hand inline-routed phases to `/implementation:implement` and re-enter here when a later worker-routed phase becomes current. Autonomously or under `code_writing: dispatch`, run remaining phases in order (independent ones together); `code_writing: dispatch` dispatches every phase (synthesizing worker rows when absent), else each phase routes per the Autonomous rule.
- `--items <path>`: item-list mode in dependency order ([reference/item-list.md](reference/item-list.md)).
- `--base <ref>`: ref worker worktrees cut from and check against (default `<remote>/<default>`). Validate every passed ref and item-list branch: only `A-Z a-z 0-9 . _ / -`, no leading `-`, passes `git check-ref-format --branch <value>`; STOP on failure. Non-default `<base>` leaves PR landing to caller.
- `--wave-cap <N>`: ceiling on concurrent worker rows across the wave's phases (floored to `⌊N⌋`, `< 1` -> `1`), the single enforcement point for a caller-configured ceiling (`/work-items:work` (if enabled) passes `${user_config.work_dispatch_concurrency_cap}` here). Precedence: `--wave-cap`, else positive `${user_config.implement_dispatch_wave_cap}` (unexpanded/empty = unset, per [manifest-reference](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value)), else internal default 3-5.

## Prerequisites (before any dispatch)

Run `/implementation:implement` Step 1 checks in place unless chained from its Step 0 (approved plan or valid item list; with a `PLAN.md`, `/planning:plan ready <PLAN.md>` (if enabled) via Skill exits 0, else stop before any brief naming each `failing=` criterion; correct non-default branch; no unrelated dirty changes). With no approved plan or item list and `native_suggestions` on, apply **Routing** (under "Boundary, the bundled `batch` skill" above) before stopping.

- Dedicated-worktree exception: when edits land in a worker worktree, the orchestrator stays on the default branch, never editing source in its own checkout (an Autonomous inline phase edits the run's worktree by path); the worker branch satisfies the branch check. Every orchestrator read, build/test gate, and phase commit targets the worker worktree (`git -C <path>` or from `<path>`), never the default checkout.

## Dispatch cadence (per worker-routed phase)

1. **Compose the brief.** Never dispatch a brief with an unresolved gap; hold back unscoped rows, name missing items, and route as divergence (an inapplicable item, e.g. item 9 with no dedicated worktree or item 12 as `Design: none`, is not a gap). Every brief includes:
   1. **Explicit scope fence:** enumerated ALLOWED and FORBIDDEN paths/actions. Compose all wave fences together before dispatching: mutually disjoint ALLOWED sets by file path written, and each row's FORBIDDEN list explicitly names the paths owned by sibling rows in the wave (never a catch-all, never naming which row/worker owns them). Non-disjoint rows run in sequential waves.
   2. **Divergence-escalation clause (verbatim):** "if an assumption in this brief proves wrong or the task requires touching anything FORBIDDEN, STOP and report. Do not improvise" followed by "STOP means stop crossing the fence, not stop working: finish everything the fence allows, then report."
   3. **Project invariants** from `CLAUDE.md`/rules and resolved `integration_posture` (`plan governs` with an approved plan).
   4. **Acceptance criteria** for the phase.
   5. **Why the phase exists** (goal served, what it enables) + the absolute `PLAN.md` path (`none` under `--items` or holdout fence).
   6. **Verbatim `## Brief` section from `PLAN.md`:** `### Problem`, `### Goal` (not the plan's own Goal; with `- Intent (why, in the user's words):`, `- Vision (where this heads):`, `- When goals conflict, prefer:`, `- Finish line:`), `### Out-of-scope`, and dependent rows of `### Load-bearing assumptions`. Write `none in plan` for absent sections (under `--items`, item `title` here and `spec` in item 12).
   7. **Commit authority:** `worker` (default) or `orchestrator` (explicitly stated; never inferred).
   8. **Plan-specified model routing**, if any.
   9. **Dedicated worktree path + anchoring (when applicable):** literal absolute path plus anchoring rule (every git command uses `git -C <literal path>`, every other command uses absolute paths, one plain command per call; no `cd`, `VAR=`, loops, or `$(...)` because worktree cwd does not persist and those shapes exit the permission fast path, per [permissions](https://code.claude.com/docs/en/permissions#read-only-commands)). A command reading config from the working directory uses its own directory flag with the literal path, or the wrapper's absolute path when the wrapper locates the repository itself; with neither, it goes to the orchestrator's main-side gate.
   10. **Worker-side provisioning (when applicable):** worker's first step is non-entering worktree creation via `/source-control:worktree` (if enabled) or `git worktree add`, then workspace `setup` from fetched default branch (skipped for untrusted input; `lib/references/workspace-environment.md`). Before first edit, fetch and verify `git -C <path> merge-base HEAD <base>` equals `<base>` (written literally; default `<remote>/<default>`, `<remote>` being the one the branch was provisioned from, not always `origin`); on mismatch, STOP and report. Provision once per item on its first dispatched phase, reusing that path later (never re-provision a checked-out item branch). First phase brings the branch current with `<base>`, commits, pushes, and returns absolute worktree path + branch name. If provisioning fails, STOP, never editing the default checkout.
   11. **Four hygiene clauses (front-loaded):** (a) bound blocking commands with `timeout <secs>` (timeout = FAIL, never interactive); (b) no issue-number back-references in code comments (`TODO(#issue)` is the only exception); (c) under `worker`, new shebang files require `chmod +x <path>`, `git add <path>`, `git update-index --chmod=+x <path>` in that order (skip symlinks); (d) under `worker` before PR opens, commit and push checkpoints early (never create PR; in a declared planned-breakage span an early push may carry a red commit only before the PR exists, checked as "passes except the declared failures"; once the PR is open, commit as you go and push a green tree once after green checks; background CI waits use `run_in_background`/Monitor with explicit timeouts, never foreground `sleep`/`--watch`/`pgrep -f` on self, per [tools-reference](https://code.claude.com/docs/en/tools-reference#time-limit-for-background-commands) and [monitor-tool](https://code.claude.com/docs/en/tools-reference#monitor-tool)).
   12. **Verbatim design excerpt** from `PLAN.md` `## Design` the phase touches; else the line `Design: none`.
   13. **Existing test/check file fence:** FORBIDDEN unless explicitly sanctioned (terms quoted verbatim from `phase-verifier`). A test or check file is "a test file, snapshot or fixture, a runner configuration or test setup file (a manifest's test script entries or runner configuration section included), a lint or hook configuration, a check script, a CI workflow, or an eval case or grader", plus any list of check files the project declares. "A change that modifies, deletes or skips an existing file of these kinds, or adds a runner configuration, setup file, check script or workflow, is sanctioned only when the dispatch explicitly authorizes it: it names that file or that change, or names changing existing tests as the phase's work. A dispatch that says only that the phase writes new tests sanctions new test files, not edits to existing ones." When the plan names a test file as changing with the behavior it pins, or names changing existing tests as the phase's work, the brief names that file or that work. New test files stay allowed under TDD; unsanctioned edits = verifier FAIL; sanctioned runner/setup edits = finding; workers needing an unsanctioned test edit STOP per item 2.
   14. **No-suppression rule:** fix lint/type findings, never suppress (except proven false positives with rule id and reason, unless project rules override).
   15. **`Structure:` line:** primary data structure organizing new logic (from design excerpt or chosen pre-dispatch), or `Structure: none`.
   16. **Scratch-file rule:** name shared-scratchpad files `<branch>-<purpose>`; never run a scratch script this worker did not write.
   17. **`Model and effort:` line:** if plan routing names a model, it wins with `effort: pin`. Otherwise pick effort from Brief/item complexity (complexity never raises the model; never below implementer binding; invent no workload or class name, copy no docs table; the effort page's per-model recommendations beat its table), naming model, effort, and matched docs rows ([choosing-a-model](https://platform.claude.com/docs/en/about-claude/models/choosing-a-model#model-selection-matrix), [effort-levels](https://platform.claude.com/docs/en/build-with-claude/effort#effort-levels), [sub-agents effort](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level)), or `effort: pin` with docs row `none` when no complexity is stated. Pass per-spawn `effort` only when differing from agent pin.
   18. **`Test-first:` line:** one failing test observed red, smallest correct code to green, returning failing + passing output (or project-declared cadence; `Test-first: none (<reason>)` with no testable logic).
   19. **`Review criteria:` line:** matching paths from the plan's Standards grounding or `docs/review/README.md` ([Resolution ladder](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/standards.md#resolution-ladder)), or `Review criteria: none`.
   20. **`Observability:` line:** absolute path of [`${CLAUDE_PLUGIN_ROOT}/reference/observability.md`](${CLAUDE_PLUGIN_ROOT}/reference/observability.md) for runtime code (service, handler, worker, CLI, hook, script), else `Observability: none (<reason>)`.
   21. **`Language idioms:` line:** for phases declaring/changing types, follow `/implementation:implement` Step 2's language idioms rule via [`${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md`](${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md) and return every required `language idioms:` line verbatim; else `Language idioms: none (<reason>)`.
   - **Shared recipe:** when 2+ briefs in a wave share a recipe, put it in one file outside ALLOWED, inside FORBIDDEN, and point briefs to its absolute path.

2. **Dispatch** by routing row `Model` column (no generic subagent types; never undercut frontmatter bindings; report any operator override per [choose-a-model](https://code.claude.com/docs/en/sub-agents#choose-a-model)):
   - `frontier`, or security-surface work whatever the row's `Model` value says (takes precedence over `sonnet` and defaults; `lib/references/loop-lane/README.md` §3): pass `implementation:implementer` a per-invocation `model` only upward (security-surface or plan-declared frontier at the frontier alias, STOP/escalate if unresolvable and never downgrade; or a session model above the binding for a single dispatch).
   - Default / absent / `opus` / unlisted: `implementation:implementer` (no per-call `model`, unless the session model resolves above the binding for a single dispatch).
   - `sonnet` (non-security-surface): check `printenv | grep -E '^(CLAUDE_CODE_USE_(BEDROCK|VERTEX|FOUNDRY|ANTHROPIC_AWS|MANTLE)|ANTHROPIC_DEFAULT_SONNET_MODEL)='`; if any provider var is non-empty and `ANTHROPIC_DEFAULT_SONNET_MODEL` is unset/empty, dispatch `implementation:implementer`; otherwise `implementation:scoped-implementer` with explicit `model: sonnet` ([model-aliases](https://code.claude.com/docs/en/model-config#model-aliases), [env-vars](https://code.claude.com/docs/en/env-vars#variables)).
   - **No concurrent frontier waves:** when >1 `implementer` or `phase-verifier` run at once and the session model or upward route resolves to the frontier tier (`fable`, or `best` where Claude Code resolves it to Fable), every agent in that wave runs at `opus` (`model: opus` or pin). A frontier-tier dispatch runs alone (no other frontier-tier agent in flight; the wave's `opus` rows may run beside it; security-surface leaves its wave rather than dropping to `opus` and never raises the rest; [version-history](https://code.claude.com/docs/en/model-config#version-history); `/multi-agent:route` (if enabled)).
   - **Pilot wide waves:** before a wave >4 rows, run 1 row and confirm plan usage remains.
   - **Drain cadence (`drain_cadence`):** `on-arrival` verifies returns as they arrive; `batched` queues returns arriving during fence composition, build gates, or commits and drains all before `[DONE]` (queued != accepted).

3. **Verify returns against direct evidence.** Inspect `git -C <path> diff --name-status <phase-start>` + `git -C <path> status --porcelain --untracked-files=all` (`<phase-start>` = previous phase commit or branch base). Reject/revert any unsanctioned item-13 test/check edit (even in mechanical phases). Unattended, recommend enabling `testing-hooks`'s `test_guards_enabled` (and `test-weaken-block: error`) when off. On a gate failure, decide whether check or worker is at fault: fix broken checks separately; reject shortcuts/hardcoding and re-brief.
4. **Build/test main-side** in the worker worktree via `/toolchain:check` (if enabled), else project command. Inside a `**Planned breakage:**` span, brief the worker with the declaration verbatim and grade its return against it (never a wider reading): pass only when new failures stay within declared paths/filter and kind.
5. **Route divergence & records.** Worker STOPs go to `/implementation:implement` Step 3 (`Major` -> `/planning:plan review` (if enabled)). Record non-STOP `problems:`, `open_questions:`, and `discoveries:` (`discovery` / `plan-confirmed` in `DEVIATIONS.md` autonomously; Step 3.5 interactively; falsified load-bearing assumption = Step 3 divergence). Every worker return is a Step 3.5 decision boundary.

### Independent phases

Phases in one parallel wave of the plan's Execution shape dispatch together by default (sequential if absent/sequential, single under `[phase]`; inline phases never join waves). Wave-wide rules span all rows: compose fences together (overlapping ALLOWED moves the later phase out, logged as deviation autonomously); one-writer rule (worker-side provisioning excludes `orchestrator`); shared wave cap/pilot/frontier rules; per-phase build gates, any per-phase verifiers, and commits (under `orchestrator` in a shared worktree, gate after the wave settles, slicing diffs by fence per verifier/commit); stay resident while siblings are in flight; Major divergence halts new dispatch, letting in-flight rows settle; a phase that actually runs competing attempts (`multi-shape` with `competing_attempts` != `off`) runs alone in its waves. Pass `name` only to a teammate of a team-routed phase, and read [reference/agent-teams.md](reference/agent-teams.md) for those phases; a non-team subagent, including a team-routed phase's fallback row, takes none.

### Operator hold

Any operator hold/pause/stand-down binds the main window and all workers/verifiers; at once read and follow [reference/operator-hold.md](reference/operator-hold.md).

### Commit authority

Brief explicitly declares `worker` (default) or `orchestrator` (never inferred; conflict with fence -> worker STOPs). Declare `orchestrator` when the plan's fence forbids staging, committing, or pushing, the orchestrator owns a commit-subject gate, or the plan pushes once; forbidding only a narrow action (force-push, opening PR) keeps `worker`. Under `orchestrator`: orchestrator creates and base-checks the assigned worktree (incompatible with worker-side provisioning); brief omits early push and shrinks exec-bit to `chmod +x` + listing; worker never writes the index or refs (`git add`, `commit`, `push`, `stash`, ...) and returns `git -C <path> status --porcelain --untracked-files=all`; verification and phase-verifier inspect uncommitted + untracked files (`diff HEAD` + `ls-files --others --exclude-standard`); orchestrator commits as soon as the phase is accepted via `git -C <path>` (staging shebang files in `chmod`/`git add`/`update-index --chmod=+x` order; when only the user can pass the commit gate, follow `/implementation:implement` Step 4 item 3: plan marks and status summary first, hand the commit to the user, write handoff last) and pushes per plan; concurrent rows sharing one worktree need disjoint fences and post-wave build gate.

### Competing attempts

Only phases marked `multi-shape` in `Attempts` run multiple attempts (`competing_attempts` != `off`, per Settings). Read [reference/competing-attempts.md](reference/competing-attempts.md) before dispatching.

### Holdout acceptance tests (opt-in)

Off unless the plan's execution shape or the user enables it; when on, read [reference/holdout-tests.md](reference/holdout-tests.md) before phase wave 1.

## Divergence in non-interactive runs

On Moderate divergence without a human, take the conservative option truest to `- Intent` with smallest blast radius, log it to `DEVIATIONS.md` beside the plan, and continue. Read [reference/non-interactive-divergence.md](reference/non-interactive-divergence.md) before the first entry, and its **Trail review** paragraph before Step 5 every run.

## Phase boundaries

- **Boundary commit:** source only (plan and `DEVIATIONS.md` stay untracked). Under worker-side provisioning, commit and push in the worker worktree via `git -C <path>`. Refresh plan pastes in PR/issue before next push or after CI finishes, never right after a push.
- **Phase-boundary review before verifier:** for phases tagged `Review: architecture|security|code-design|concurrency`, after build/test passes and before any per-phase `phase-verifier` and the commit, run `/review:quality-gate` (if enabled) (`<mode> --worktree <path> --base <phase-start> --report-only`; add `--quality-bar <val>` if in plan; `concurrency` -> `slice concurrency`), else a fresh-context subagent on the same diff/tag/scale noting `review` plugin would run it. Then follow Sequence and "A CRITICAL on the re-review" in [../implement/context/phase-review.md](../implement/context/phase-review.md) (one fix brief under the phase fence for CRITICAL/IMPORTANT findings, then re-review). If unattended permissions deny `git -C` reads (never add an allow rule or retry the review in another shape), log `discovery` (`unverified`) in `DEVIATIONS.md`, report in Step 5, and proceed.
- **Fresh-context `phase-verifier`:** when Gates call for one (per-phase, or once at Completion), dispatch `implementation:phase-verifier` with binary criteria (per-phase: the phase's; at Completion: those of every phase without a per-phase verdict, the stated purpose of each post-phase orchestrator source commit, and any Brief outcome criteria they touch), diff (per-phase: the phase's; at Completion: `<from>..HEAD`, where `<from>` is the run's base, or the boundary commit of the last phase in an unbroken per-phase-verified run from the first phase; rationale withheld), item-13 sanctions verbatim (`none` if none), holdout info if on, and `**Planned breakage:**` line if inside a span (red passes only for declared failures; closing Phase `<M>` must be green). When holdouts are on or the diff touches fenced test/check paths, build a throwaway detached worktree of HEAD + uncommitted + untracked files (`git -C <path> worktree add --detach <tmp> HEAD`, then `git -C <path> diff --binary HEAD | git -C <tmp> apply`, then `git -C <path> ls-files -z --others --exclude-standard | tar -C <path> --null -T - -cf - | tar -C <tmp> -xf -`), hand its path to the verifier, and remove it afterward. Match the implementer's upward model tier if above binding (frontier runs alone; on high-stakes phases prefer an enabled cross-vendor advisor, fresh-context fallback). Mechanical carve-out and `verification` level follow Gates.
- **Head-SHA binding & post-phase commits:** record each verdict with its judged head SHA in plan marks and `DEVIATIONS.md` (under `orchestrator`, against the boundary commit capturing that tree). Any rebase/new commit before `[DONE]` voids the verdict; re-gate and re-verify. Post-phase orchestrator source commits are covered by the completion verifier, which returns before push/PR; a source commit after its verdict voids it and re-runs it (docs-only exempt; `INCONCLUSIVE` and `light`/`off` per Gates).
- **Completion:** when all phases finish, run the completion verifier first (none when per-phase verdicts cover every phase and no source commit followed them), then autonomous trail review, then `/implementation:implement` Step 5 with the `PLAN.md` path (`none` under `--items`) and every worker-returned `language idioms:` line.

### Resident-vs-clear at phase boundaries

Clear/switch/end boundaries run `/implementation:implement` Step 4 in full; resident ones run only durable steps (verdict + plan marks, `DEVIATIONS.md` entry, commit). Stay resident unless (a) harness/user signals a heavy window (route via `/session-flow:workflow` (if enabled); never self-poll context stats; [context-window](https://code.claude.com/docs/en/context-window#when-your-context-fills-up)), (b) next phase is inline-routed, or (c) model/domain switch pending. Autonomously, continue to the next phase in the same turn unless (a)-(c), Major divergence, a human blocker, or a destructive, irreversible, or outward action the plan does not cover.

## Next

- Coverage not yet planned: `/testing:plan`.
- New tests unchecked: `/testing:audit`.
- Runtime-affecting change: `/testing:run-e2e`.
- Tests planned, checked, and green: `/review:quality-gate`.

## Gotchas

- **One fix brief per head (open PR):** wait for all pending checks and reviews (bounded background wait via the `/source-control:pull-request` (if enabled) monitor, else on the head's checks and threads, noting once that `source-control` would run it), then put every failing check (with log excerpts), unresolved review thread, and verifier failure into one fix brief, have the worker push once, and brief again only on new findings from the new head.

## Related

- Inline: `/implementation:implement`.
- Major divergence / replan: `/planning:plan`.
- Role model and effort routing: `/multi-agent:route`.
- Build/test gate: `/toolchain:check`.
- Outcome verification after review: `/verification:confirm`.
