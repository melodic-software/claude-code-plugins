---
description: "Orchestrate a plan or work-item list via scope-fenced worker subagents (capped waves, direct-evidence verification, main-side build/test). Use when the plan routes phases to workers, the session runs autonomously, or the user asks for workers ('dispatch to workers', 'run with subagents', 'in parallel'). Not for inline: /implementation:implement."
argument-hint: "[phase] [--unattended] [--items <path>] [--base <ref>] [--wave-cap <N>]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: implement
  summary: Orchestrate worker subagents to execute an approved plan
---

# Implement dispatch

**Arguments.** `[phase] [--unattended] [--items <path>] [--base <ref>] [--wave-cap <N>]`. e.g., `/implementation:implement-dispatch phase-2 --wave-cap 3`, `/implementation:implement-dispatch --items findings.md --base origin/integration/billing`

## Purpose

Orchestrated variant of `/implementation:implement`: the main window dispatches scope-fenced workers and verifies returns against direct evidence instead of editing inline.

## Gates

- **One git writer per worktree, under either authority.** Under commit authority `worker`, rows sharing a worktree run sequentially regardless of `--wave-cap`. Concurrent rows in one worktree require `orchestrator` authority ([git-worktree](https://git-scm.com/docs/git-worktree#_description)).
- **Verify before accepting.** Promote every worker claim to direct evidence (diff, grep, file read). Never accept a worker's green claim as the build signal; run the build/test gate main-side (`/toolchain:check` (if enabled), else the project command).
- **Verify each phase before marking it `[DONE]`.** Dispatch the fresh-context `phase-verifier` in every mode for any phase beyond a mechanical, behavior-preserving change, and for every post-phase orchestrator source commit (no mechanical carve-out; docs-only exempt). When `verify_mechanical_phases` resolves `false`, verify a mechanical, behavior-preserving phase from the diff plus the build/test signal and record that verdict against the head SHA; when `true`, the mechanical carve-out is off and every phase runs the verifier. Resolve `verification` once before the first boundary via `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin implementation --skill implement-dispatch --file docs/conventions/implementation.yaml` and report its line ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md)): `strict` forces `verify_mechanical_phases: true`; `light` and `off` skip both verifiers and write `verification: skipped (<level>)` in the plan mark and `DEVIATIONS.md` (never verifying inline in its place), unless `verify_mechanical_phases` resolved `true`, which overrides and keeps the verifier.
- **Major divergence (fundamental assumption wrong) still STOPS even autonomously.** Park with a handoff rather than improvising a new design.
- **An `INCONCLUSIVE` return is not a verdict.** Leave the phase unmarked and re-dispatch one fresh verifier narrowed to the named gap. A second `INCONCLUSIVE` on the same criteria escalates like a divergence. Surface subagent results before ending the turn.

## When this skill applies (vs `/implementation:implement`)

- **Autonomous** (goal/loop harness, autonomous-ready plan, or explicit orchestration): orchestrated cadence is the default even when the plan routes every phase to the main window: synthesize per-phase worker rows (never volume edits from the orchestrator). A main-window phase too small to repay a worker (a few files, no independent pieces) may run inline instead (never under `code_writing: dispatch`), only when all four hold: neither security-surface nor routed `frontier`; orchestrator's model is at or above `implementation:implementer`; the run already has the target worktree (an earlier worker's persisted worktree or the assigned worktree; a first worker-provisioned phase has none, so it dispatches); and no row is in flight in that worktree (orchestrator is its one writer). Edit that worktree by absolute path without entering it (never the default-branch checkout), commit via `git -C <path>` (pushed per Commit authority), and still run its build/test gate and Phase boundaries verifier. Default wave cap: 3-5 concurrent rows (overridden by `--wave-cap` or operator option); pilot 1 row before a wave wider than ~4.
- **Interactive:** worker-routed phases run here; inline-routed phases (or absent routing table) run in `/implementation:implement` unless `code_writing` resolves `dispatch`.
- **`code_writing: dispatch`:** synthesize `implementation:implementer` worker rows for every main-session phase with no inline carve-out and dispatch in order; never hand back inline. Report one line if invoked directly (e.g., `code_writing: dispatch (user option)`).

## Settings

Resolve each key once per run per [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md) and [`${CLAUDE_PLUGIN_ROOT}/schemas/implementation.schema.json`](${CLAUDE_PLUGIN_ROOT}/schemas/implementation.schema.json) (layers lowest-first: default, user option where literal `${user_config.*}` means unset, repo `docs/conventions/implementation.yaml` under the git-root rule). Invalid values are named with file/option, key, and value and that layer is dropped (valid higher layer still wins, else default, never a lower layer). Report one line per key with supplying layer (e.g., `drain_cadence: batched (user option)`, `competing_attempt_count: 3 (default)`).

| Key | User option | Values (default first) | Used in |
|---|---|---|---|
| `code_writing` | `${user_config.code_writing}` | `inline`, `dispatch` | When this skill applies |
| `drain_cadence` | `${user_config.drain_cadence}` | `on-arrival`, `batched` | Dispatch cadence step 2 |
| `competing_attempts` | `${user_config.competing_attempts}` | `suggest`, `off`, `auto` | Competing attempts |
| `competing_attempt_count` | `${user_config.competing_attempt_count}` | `3`, integer `2..5` | Competing attempts |
| `verify_mechanical_phases` | `${user_config.verify_mechanical_phases}` | `false`, `true` | Gates, Phase boundaries |
| `native_suggestions` | `${user_config.native_suggestions}` | `on`, `off` | Routing |

**Floor exception:** `verify_mechanical_phases` takes `true` if any layer (user option, working-tree repo file, or `git show origin/HEAD:docs/conventions/implementation.yaml`) sets `true`. Report supplying layer or `default`.

## Boundary, the bundled `batch` skill

`/batch` (bundled, user-only; never model-invoked) fans out ad-hoc mechanical edits across independent worktrees ([reference/native-batch.md](reference/native-batch.md)). This skill executes an approved plan or spec'd item list with fences, direct-evidence verification, main-side build gates, and phase-verifier.

- **Lever check before fan-out:** before composing multi-unit rows or offering `/batch`, invoke `/discipline:script-the-deterministic-work lever-check <block summary>` (if enabled) asking whether one lever pass covers all units. If unavailable, apply `deterministic` (each unit's edit follows from its text alone) and note that in one line. On `build-a-lever` with `one-pass: yes`, replace per-unit rows with one worker row that builds the lever, hand-edits one unit, diffs lever vs hand edit, verifies idempotency (second run produces no diff), then runs across all units (no `/batch` offer).

**Routing.** When `native_suggestions` (Settings) resolves `off`, write nothing about `/batch` (no offer, no skipped/withheld line, `--unattended` included). When `on` and no approved plan or item list exists for a large mechanical change that splits into independent units, apply this rule at the prerequisite check before stopping or writing any brief: with `--unattended`, omit the offer, write `Withheld suggestion (unattended): /batch` in the output, and ask no question; otherwise offer it to the person: If /batch is available in your session (gate basis: [reference/native-batch.md](reference/native-batch.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run `/batch <instruction>` instead of or alongside this skill. Never assume `/batch` is available.

## Arguments

- `--unattended` (anywhere): no human present; governs `/batch` offer under Routing.
- `[phase]`: scopes to that phase (cannot combine with `--items`). Otherwise walk remaining phases in order, never dispatching a later worker-routed phase past an incomplete earlier phase it is not independent of; in interactive `code_writing: inline`, hand inline-routed phases to `/implementation:implement` and re-enter here when a later worker-routed phase becomes current. Under autonomous mode and `code_writing: dispatch`, run remaining phases in order (independent phases together, synthesizing worker rows when absent); each phase dispatches, except autonomous mode may run a phase inline under the Autonomous small-phase carve-out unless `code_writing` resolves `dispatch`.
- `--items <path>`: item-list mode in dependency order ([reference/item-list.md](reference/item-list.md)).
- `--base <ref>`: ref worker worktrees cut from and check against (default `<remote>/<default>`). Validate every passed ref and item-list branch: only `A-Z a-z 0-9 . _ / -`, no leading `-`, passes `git check-ref-format --branch <value>`; STOP on failure. Non-default `<base>` leaves PR landing to caller.
- `--wave-cap <N>`: ceiling on concurrent worker rows across all phases in the wave (floored to `⌊N⌋`, `< 1` -> `1`), and the single enforcement point for a caller-configured ceiling (`/work-items:work` (if enabled) passes `${user_config.work_dispatch_concurrency_cap}` here). Precedence: `--wave-cap`, else positive `${user_config.implement_dispatch_wave_cap}` (unexpanded/empty = unset, per [manifest-reference](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value)), else internal default 3-5.

## Prerequisites (before any dispatch)

Run `/implementation:implement` Step 1 checks in place (approved plan or valid item list; plan ready: with a `PLAN.md`, `/planning:plan ready <PLAN.md>` (if enabled) via the Skill tool exits 0, else stop before any brief and name each criterion its `failing=` line lists; correct non-default branch; no unrelated dirty changes) if not already chained from Step 0. If no approved plan or item list exists for a large mechanical fan-out across independent units, apply **Routing** (under "Boundary, the bundled `batch` skill" above) before stopping.

- **Dedicated-worktree exception:** when edits land in a worker worktree, the orchestrator stays on the default branch and never edits source in its own checkout (the Autonomous small-phase carve-out edits the run's existing worktree by path); the worker branch discharges the branch check. Every orchestrator read, build/test gate, and phase commit runs against the worker worktree (`git -C <path>` or from `<path>`), never the default checkout.

## Dispatch cadence (per worker-routed phase)

1. **Compose the brief.** Do not dispatch any brief with an unresolved gap; hold back unscoped rows, name missing items, and route as divergence (an item that does not apply, such as item 9 with no dedicated worktree or item 12 as `Design: none`, is not a gap). Every brief includes:
   1. **Explicit scope fence:** enumerated ALLOWED and FORBIDDEN paths/actions. Compose all wave fences together before dispatching: mutually disjoint ALLOWED sets by file path written, and each row's FORBIDDEN list explicitly names the paths owned by sibling rows in the wave (never a catch-all, never naming which row/worker owns them). Non-disjoint rows run in sequential waves.
   2. **Divergence-escalation clause (verbatim):** "if an assumption in this brief proves wrong or the task requires touching anything FORBIDDEN, STOP and report. Do not improvise" followed by "STOP means stop crossing the fence, not stop working: finish everything the fence allows, then report."
   3. **Project invariants** from `CLAUDE.md`/rules and resolved `integration_posture` (`plan governs` when an approved plan exists).
   4. **Acceptance criteria** for the phase.
   5. **Reason the phase exists** (goal served, what it enables) + orchestrator's absolute `PLAN.md` path (`none` under `--items` or holdout fence).
   6. **Verbatim `## Brief` section from `PLAN.md`:** `### Problem`, `### Goal` (not the plan's own Goal; with `- Intent (why, in the user's words):`, `- Vision (where this heads):`, `- When goals conflict, prefer:`, `- Finish line:`), `### Out-of-scope`, and dependent rows of `### Load-bearing assumptions`. Write `none in plan` for absent sections (under `--items`, item `title` here and `spec` in item 12).
   7. **Commit authority:** `worker` (default) or `orchestrator` (explicitly stated; never inferred).
   8. **Plan-specified model routing**, if any.
   9. **Dedicated worktree path + anchoring (when applicable):** literal absolute path plus anchoring rule (every git command uses `git -C <literal path>`, every other command uses absolute paths, one plain command per call; no `cd`, `VAR=`, loops, or `$(...)` because worktree cwd does not persist and those shapes exit the permission fast path, per [permissions](https://code.claude.com/docs/en/permissions#read-only-commands)). A command that reads its configuration from the working directory runs through its own directory flag with the literal path, or by the wrapper's absolute path when the wrapper finds the repository from its own location; a command with neither goes to the orchestrator's main-side gate.
   10. **Worker-side provisioning (when applicable):** worker's first step is non-entering worktree creation via `/source-control:worktree` (if enabled) or `git worktree add`, then workspace `setup` from fetched default branch (skipped for untrusted input; `docs/contracts/workspace-environment/README.md`). Before first edit, fetch and verify `git -C <path> merge-base HEAD <base>` equals `<base>` (written literally; `<base>` defaults to `<remote>/<default>`, where `<remote>` is the remote the branch was provisioned from, not always `origin`); on mismatch, STOP and report. Provision once per item on the first dispatched phase; never re-provision an already-checked-out item branch, and reuse that path on later phases. First phase brings branch current with `<base>`, commits, pushes, and returns absolute worktree path + branch name. If provisioning fails, STOP rather than editing default checkout.
   11. **Four hygiene clauses (front-loaded):** (a) bound blocking commands with `timeout <secs>` (timeout = FAIL, never interactive); (b) no issue-number back-references in code comments (`TODO(#issue)` is the only exception); (c) under `worker`, new shebang files require `chmod +x <path>`, `git add <path>`, `git update-index --chmod=+x <path>` in that order (skip symlinks); (d) under `worker` before PR opens, commit and push checkpoints early (never create PR; inside a declared planned-breakage span, the early push may carry a red commit only before the PR exists, and its check is "passes except the declared failures"; once the PR is open, commit as you go and push once after green checks, pushing only a green tree; background CI waits use `run_in_background`/Monitor with explicit timeouts, never foreground `sleep`/`--watch`/`pgrep -f` on self, per [tools-reference](https://code.claude.com/docs/en/tools-reference#time-limit-for-background-commands) and [monitor-tool](https://code.claude.com/docs/en/tools-reference#monitor-tool)).
   12. **Verbatim design excerpt** from `PLAN.md` `## Design` touched by the phase; with no `## Design` section or none touched, the brief writes the line `Design: none`.
   13. **Existing test/check file fence:** FORBIDDEN unless explicitly sanctioned (terms quoted verbatim from `phase-verifier`). A test or check file is "a test file, snapshot or fixture, a runner configuration or test setup file (a manifest's test script entries or runner configuration section included), a lint or hook configuration, a check script, a CI workflow, or an eval case or grader", plus any list of check files the project declares. "A change that modifies, deletes or skips an existing file of these kinds, or adds a runner configuration, setup file, check script or workflow, is sanctioned only when the dispatch explicitly authorizes it: it names that file or that change, or names changing existing tests as the phase's work. A dispatch that says only that the phase writes new tests sanctions new test files, not edits to existing ones." When the plan names a test file as changing with the behavior it pins, or names changing existing tests as the phase's work, the brief names that file or that work. New test files stay allowed under TDD; unsanctioned edits = verifier FAIL; sanctioned runner/setup edits = finding; workers needing an unsanctioned test edit STOP per item 2.
   14. **No-suppression rule:** fix lint/type findings rather than suppressing; only proven false positives may be suppressed with rule id and reason (unless project rules override).
   15. **`Structure:` line:** primary data structure organizing new logic (from design excerpt or chosen before dispatch), or `Structure: none`.
   16. **Scratch-file rule:** name shared-scratchpad files `<branch>-<purpose>`; never run a scratch script this worker did not write in this task.
   17. **`Model and effort:` line:** if plan routing names a model, it wins with `effort: pin`. Otherwise pick effort from Brief/item complexity (complexity alone never raises the model; never below implementer binding; the line invents no workload or class name and copies no docs table; the effort page's per-model recommendations win where they differ from its table), naming model, effort, and matched docs rows ([choosing-a-model](https://platform.claude.com/docs/en/about-claude/models/choosing-a-model#model-selection-matrix), [effort-levels](https://platform.claude.com/docs/en/build-with-claude/effort#effort-levels), [sub-agents effort](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level)), or `effort: pin` with docs row `none` when no complexity is stated. Pass per-spawn `effort` only when differing from agent pin.
   18. **`Test-first:` line:** one failing test observed red, smallest correct code to pass green, returning failing + passing output (or project-declared cadence; `Test-first: none (<reason>)` when no testable logic).
   19. **`Review criteria:` line:** matching paths from plan's Standards grounding or `docs/review/README.md` ([Resolution ladder](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/standards/README.md#resolution-ladder)), or `Review criteria: none`.
   20. **`Observability:` line:** absolute path of [`${CLAUDE_PLUGIN_ROOT}/reference/observability.md`](${CLAUDE_PLUGIN_ROOT}/reference/observability.md) for runtime code (service, handler, worker, CLI, hook, script), else `Observability: none (<reason>)`.
   21. **`Language idioms:` line:** for phases declaring/changing types, follow `/implementation:implement` Step 2's language idioms rule via [`${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md`](${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md) and return every required `language idioms:` line verbatim; else `Language idioms: none (<reason>)`.
   - **Shared recipe:** when 2+ briefs in a wave share one recipe, put it in one file outside ALLOWED and inside FORBIDDEN, and point briefs to its absolute path.

2. **Dispatch** by routing row `Model` column (never generic subagent types; never undercut frontmatter bindings; report any operator override per [choose-a-model](https://code.claude.com/docs/en/sub-agents#choose-a-model)):
   - `frontier`, or security-surface work whatever the row's `Model` value says (takes precedence over `sonnet` and defaults; `docs/contracts/loop-lane/README.md` §3): pass `implementation:implementer` a per-invocation `model` only upward (security-surface or plan-declared frontier at the frontier alias, STOP/escalate if unresolvable and never downgrade; or a session model above the binding for a single dispatch).
   - Default / absent / `opus` / unlisted: `implementation:implementer` (no per-call `model`, unless the session model resolves above the binding for a single dispatch).
   - `sonnet` (non-security-surface): check `printenv | grep -E '^(CLAUDE_CODE_USE_(BEDROCK|VERTEX|FOUNDRY|ANTHROPIC_AWS|MANTLE)|ANTHROPIC_DEFAULT_SONNET_MODEL)='`; if any provider var is non-empty and `ANTHROPIC_DEFAULT_SONNET_MODEL` is unset/empty, dispatch `implementation:implementer`; otherwise `implementation:scoped-implementer` with explicit `model: sonnet` ([model-aliases](https://code.claude.com/docs/en/model-config#model-aliases), [env-vars](https://code.claude.com/docs/en/env-vars#variables)).
   - **No concurrent frontier waves:** when >1 `implementer` or `phase-verifier` runs concurrently and the session model or upward route resolves to the frontier tier (`fable`, or `best` where Claude Code resolves it to Fable), every agent in that wave runs at `opus` (`model: opus` or pin). A frontier-tier dispatch runs alone (alone means no other frontier-tier agent is in flight; the wave's `opus` rows may run beside it; security-surface leaves its wave rather than dropping to `opus` and never raises the rest; [version-history](https://code.claude.com/docs/en/model-config#version-history); `/multi-agent:route` (if enabled)).
   - **Pilot wide waves:** before a wave >4 rows, run 1 row first and confirm plan usage remains.
   - **Drain cadence (`drain_cadence`):** `on-arrival` verifies returns as they arrive while composing next briefs/gates; `batched` queues returns arriving during fence composition, build gates, or commits and drains all before `[DONE]` (queued != accepted).

3. **Verify returns against direct evidence.** Inspect `git -C <path> diff --name-status <phase-start>` + `git -C <path> status --porcelain --untracked-files=all` (`<phase-start>` = previous phase commit or branch base). Reject/revert any unsanctioned item-13 test/check edit (even in mechanical phases). Under unattended runs, recommend enabling `testing-hooks` plugin's `test_guards_enabled` (and `test-weaken-block: error`) in output when off. Before acting on a gate failure, decide whether the check or worker is at fault: fix broken checks in a separate change, reject shortcuts/hardcoding and re-brief.
4. **Build/test main-side** in the worker worktree via `/toolchain:check` (if enabled), else project command. Inside a `**Planned breakage:**` span, brief the worker with the declaration verbatim and grade its return against it (never against a wider reading), passing only when new failures stay strictly within declared paths/filter and kind.
5. **Route divergence & records.** Worker STOPs go through `/implementation:implement` Step 3 (`Major` -> `/planning:plan review` (if enabled)). Record non-STOP `problems:`, `open_questions:`, and `discoveries:` (`discovery` / `plan-confirmed` in `DEVIATIONS.md` autonomously; Step 3.5 interactively; falsified load-bearing assumption = Step 3 divergence). Every worker return is a Step 3.5 decision boundary.

### Independent phases

Phases in the same parallel wave of the plan's Execution shape dispatch together by default (sequential if absent/sequential, or single if `[phase]` specified; inline phases never join waves). Wave-wide rules apply across all rows: compose fences together (overlapping ALLOWED moves later phase out, logged as deviation autonomously); one-writer rule (worker-side provisioning cannot combine with `orchestrator`); shared wave cap/pilot/frontier rules; per-phase build gates, verifiers, and commits (under `orchestrator` in a shared worktree, run gate after wave settles, slice diffs by fence for each verifier/commit); stay resident while sibling phases are in flight; Major divergence halts new dispatch while letting in-flight rows settle; a phase that actually runs competing attempts (`multi-shape` with `competing_attempts` != `off`) runs alone in its waves. Never pass a `name` on non-team subagents; for team-routed phases read [reference/agent-teams.md](reference/agent-teams.md).

### Operator hold

Any operator hold/pause/stand-down binds main window and all workers/verifiers; immediately read and follow [reference/operator-hold.md](reference/operator-hold.md).

### Commit authority

Brief explicitly declares `worker` (default) or `orchestrator` (never inferred; conflict with fence -> worker STOPs). Declare `orchestrator` when the plan's fence forbids staging, committing, or pushing, the orchestrator owns a commit-subject gate, or the plan has a push-once rule; a fence forbidding only a narrow action (force-push, opening PR) leaves the mode at `worker`. Under `orchestrator`: orchestrator creates and base-checks the assigned worktree (incompatible with worker-side provisioning); brief omits early push and shrinks exec-bit to `chmod +x` + listing; worker never runs `git add`, `git commit`, `git push`, `git stash`, or any other index or ref write, and returns `git -C <path> status --porcelain --untracked-files=all`; verification and phase-verifier inspect uncommitted + untracked files (`diff HEAD` + `ls-files --others --exclude-standard`); orchestrator commits as soon as the phase is accepted via `git -C <path>` (staging shebang files in `chmod`/`git add`/`update-index --chmod=+x` order; when only the user can pass the commit gate, follow `/implementation:implement` Step 4 item 3: plan marks and status summary first, hand the commit to the user, write handoff last) and pushes per plan; concurrent rows sharing one worktree need disjoint fences and post-wave build gate.

### Competing attempts

Only phases marked `multi-shape` in `Attempts` run multiple attempts (`competing_attempts` != `off`; settings resolved per Settings). Read [reference/competing-attempts.md](reference/competing-attempts.md) before dispatching.

### Holdout acceptance tests (opt-in)

Off unless plan execution shape or user enables it; when on, read [reference/holdout-tests.md](reference/holdout-tests.md) before phase wave 1.

## Divergence in non-interactive runs

On Moderate divergence without a human, choose the conservative option truest to `- Intent` with smallest blast radius, log to `DEVIATIONS.md` beside the plan, and continue. Read [reference/non-interactive-divergence.md](reference/non-interactive-divergence.md) before the first entry, and read its **Trail review** paragraph before Step 5 on every run.

## Phase boundaries

- **Boundary commit:** source only (plan and `DEVIATIONS.md` stay untracked/ignored). Under worker-side provisioning, commit and push in worker worktree via `git -C <path>`. Refresh plan pastes in PR/issue before next push or after CI finishes, never right after a push.
- **Phase-boundary review before verifier:** for phases tagged `Review: architecture|security|code-design|concurrency`, after build/test passes and before `phase-verifier` and commit, run `/review:quality-gate` (if enabled) (`<mode> --worktree <path> --base <phase-start> --report-only`; add `--quality-bar <val>` if in plan; `concurrency` -> `slice concurrency`), else a fresh-context subagent on the same diff/tag/scale noting `review` plugin would run it. Then follow Sequence and "A CRITICAL on the re-review" in [../implement/context/phase-review.md](../implement/context/phase-review.md) (fix CRITICAL/IMPORTANT findings in one fix brief under the phase fence, then re-review). If unattended permissions deny `git -C` reads (these reads use the existing permission posture; never add an allow rule for them or retry the review in another shape), log `discovery` (`unverified`) in `DEVIATIONS.md`, report in Step 5, and proceed to verifier.
- **Fresh-context `phase-verifier`:** dispatch `implementation:phase-verifier` with binary criteria, diff (rationale withheld), item-13 sanctions verbatim (`none` if none), holdout info if on, and `**Planned breakage:**` line if inside a span (red passes only for declared failures; closing Phase `<M>` must be green). When holdouts are on or diff touches fenced test/check paths, create a throwaway detached worktree holding HEAD + uncommitted + untracked files (`git -C <path> worktree add --detach <tmp> HEAD`, then `git -C <path> diff --binary HEAD | git -C <tmp> apply`, then `git -C <path> ls-files -z --others --exclude-standard | tar -C <path> --null -T - -cf - | tar -C <tmp> -xf -`), hand its path to the verifier (without it the verifier can only report the re-run was not possible), and remove afterward. Match upward model tier if implementer ran above binding (frontier runs alone; prefer enabled cross-vendor advisor on high-stakes phases with fresh-context fallback). Mechanical carve-out and `verification` level follow Gates.
- **Head-SHA binding & post-phase commits:** record every verdict with the head SHA it judged in plan marks and `DEVIATIONS.md` (under `orchestrator`, against the boundary commit capturing that tree). Any rebase/new commit before `[DONE]` voids the verdict and requires re-gating and re-verifying. Post-phase orchestrator source commits get `phase-verifier` before push/PR (diff = commit vs last phase-boundary commit; binary criteria = commit's stated purpose plus any Brief outcome criteria it touches; rationale withheld; model binding and `INCONCLUSIVE` per Gates; docs-only exempt; `light`/`off` skips per Gates).
- **Completion:** when all phases finish, run the post-phase verifier first, then autonomous trail review, then `/implementation:implement` Step 5 with the `PLAN.md` path (`none` under `--items`) and every worker-returned `language idioms:` line.

### Resident-vs-clear at phase boundaries

Clear/switch/end boundaries run `/implementation:implement` Step 4 in full; resident boundaries run only durable steps (verdict + plan marks, `DEVIATIONS.md` entry, commit). Stay resident unless (a) harness/user signals a heavy window (route via `/session-flow:workflow` (if enabled); never self-poll context stats; [context-window](https://code.claude.com/docs/en/context-window#when-your-context-fills-up)), (b) next phase is inline-routed, or (c) model/domain switch pending. Autonomously, continue to next phase in the same turn unless (a)-(c), Major divergence, a human blocker, or a destructive, hard-to-undo, or outward action the plan does not cover.

## Next

- Coverage not yet planned: `/testing:plan`.
- New tests unchecked: `/testing:audit`.
- Runtime-affecting change: `/testing:run-e2e`.
- Tests planned, checked, and green: `/review:quality-gate`.

## Gotchas

- **One fix brief per head (open PR):** wait for all pending checks and reviews to finish (a bounded background wait via `/source-control:pull-request` (if enabled) monitor, else on the head's checks and threads directly noting once that `source-control` would run that monitor), then gather every failing check (with log excerpts), unresolved review thread, and verifier failure into one consolidated fix brief, have the worker push once, and dispatch another brief only if the new head produces new findings.

## Related

- Inline implementation: `/implementation:implement`.
- Major divergence / replan: `/planning:plan`.
- Role model and effort routing: `/multi-agent:route`.
- Main-side build/test gate: `/toolchain:check`.
- Outcome verification after review: `/verification:confirm`.
