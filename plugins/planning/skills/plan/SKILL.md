---
description: "Produce structured implementation plans (goal, approach, test strategy, blast radius, parallelism, approval gate before code) in PLAN.md for fresh-session handoff, plus `review` (audit existing plan) and `close-out`. Use to write implementation plan/approach ('plan this', 'architect this', 'review this plan'). Not for options: /planning:brainstorm."
argument-hint: "[task|review|close-out|ready <plan>] [--unattended] [--reader guardrails|standard|step-by-step]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: plan
  summary: Produce a structured implementation plan with an approval gate
allowed-tools: ["Workflow(planning:plan-panel)", 'Bash(node "${CLAUDE_PLUGIN_ROOT}/scripts/setting.mjs" get native_suggestions:*)']
---

# Plan

**Arguments.** `[task|review|close-out|ready <plan>] [--unattended] [--reader guardrails|standard|step-by-step]`. e.g., /planning:plan add caching to query handlers, /planning:plan #`<map>`, /planning:plan review, /planning:plan close-out --reader guardrails, /planning:plan ready .work/retry/PLAN.md. Take `--reader <depth>` out of `$ARGUMENTS` before routing; it sets the "Reader depth" of the published copy.

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit docs/conventions/gather-block/block.md, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Current branch, `git branch --show-current`
- Default branch, `git symbolic-ref --short refs/remotes/origin/HEAD` (strip the remote prefix; on a failure use `git config init.defaultBranch`, else unknown)
- Recent commits, `git log --oneline -5`
- Working tree status (empty = clean), `git status --porcelain | head -10`

## Variables

Arguments: `$ARGUMENTS`

## Purpose

Every implementation starts with a clear design, evidence, a test strategy, and user sign-off before any code is written. This is **not** Claude Code's built-in plan mode (what that mode does: [Analyze before you edit with plan mode](https://code.claude.com/docs/en/permission-modes#analyze-before-you-edit-with-plan-mode)); this skill is a separate *planning discipline* that can run inside it. It consumes exploration, research, and `/planning:design` (types, interface contracts, module boundaries, package topology) and produces a plan the user approves before execution. Match planning depth to blast radius: a one-file fix gets a brief plan; a cross-cutting architecture change gets a full plan with stress-testing and research-iterate loops.

**Level this skill decides: files and symbols**, which files change and which functions, types and tests each phase touches; behavior is the interview's Brief, and interfaces and interface contracts are `/planning:design`'s.

**Skip the plan when one sentence covers the change.** First try to write the whole diff as one sentence. The test passes when no design question is open and that sentence describes every edit. A behavior choice the request or Brief leaves unsaid (when, how often or under what condition the changed code acts, such as whether a cache entry is refreshed on read or on write) is an open design question even when you would pick an answer or the sentence covers both options: the test fails, and the choice goes to Step 4.6 as a question or a tagged decision. Names, formatting and which file or function holds an edit are the sentence's own detail, not such a choice. How this skill was reached decides what happens next:

- **Invoked proactively** (nobody asked for a plan): say the change fits one sentence, give the sentence, and skip the plan. No plan-reviewer, no PLAN.md draft.
- **Invoked on an explicit request** (`/planning:plan`, "plan this"): say the change fits one sentence, give the sentence, and ask whether to plan it anyway. Write a plan only after a yes; then the Trivial row of the Step 2 scale table applies. A run with nobody to ask records the sentence and skips the plan.

## Design defaults against the plan

For **non-trivial / multi-layer** plans, Step 2 walks its design-default checklist **against the plan**: confirm the plan carries the resolved threads in PLAN.md's `## Design` section (and the design artifacts behind it) rather than re-deriving the axes. Configurability, extension points, observability, and testability are design threads owned by `/planning:design`'s "Design defaults"; type-collaboration shape is its type modeling. The principle and lifecycle-and-reversibility threads `/planning:design-handoff` requires are audited the same way: resolved, directional or tagged-deferred (at quality bar `prototype`, named as deferred); a missing one routes back through `/planning:design-handoff`, except under an early exit (an early-exit `design-resolution.md`, or a one-line `## Design` record), which carries neither. Audit that the plan carries their resolutions, don't re-open them. When a phase is tagged for a phase-boundary review, confirm the Brief carries a `Quality bar:` line: that review rates at it ([context/plan-template.md](context/plan-template.md) "Phase Review tags"). Magic-literal hygiene stays plan's own review check against the consuming project's review conventions when it declares them.

## Action Router

Parse `$ARGUMENTS` to determine the action, after taking out `--unattended` wherever it appears (the caller declaring that nobody is present; it governs the `/plan` offer under "Routing"):

| Argument | Action | Use case |
|----------|--------|----------|
| *(empty)* | **Smart default** | If a plan exists in conversation, offer to finalize/review; if exploration and research are done, start planning; otherwise suggest prerequisites |
| `<task description>` | **Full planning** | Run the complete planning process for the described task |
| `#<map> [task description]` | **Plan from a map issue** | Full planning with a tracker item (`#<n>`, qualified ID or URL) as its source; Step 1 reads its decisions |
| `review` | **Plan review** | Critique an existing plan for completeness, feasibility, and alignment with the project's conventions |
| `close-out` | **Close-out** | Run the PR-time close-out (below) for an approved plan: publish PLAN.md to the PR body and the linked issue, record durable decisions as an ADR, file follow-ups to the tracker |
| `ready <PLAN.md> [--ledger <ledger>]` | **Readiness check** | Run before implementation starts: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-plan-ready.sh" [--ledger <ledger>] <PLAN.md>` (criteria: its `--help`), then report its `criterion=` lines and last line verbatim and stop. Exit 0 means ready; non-zero means not ready, and `failing=` names each failed criterion |

## Planning Process

### Gates

These hold after a compaction re-attach. Later steps say how to carry them out.

**Verification.** These gates sit near the top so they stay inside the part of this skill that is re-attached after auto-compaction; `tests/reattach-slice.test.sh` stands in for that part with the first 20,000 bytes. How much is re-attached: [Skill content lifecycle](https://code.claude.com/docs/en/skills#skill-content-lifecycle).

- **Reviewer.** Before presenting, dispatch a fresh-context plan-reviewer sub-agent only when the first matching rule says so: the `verification` level (Step 3) `light` or `off` skips it, unless the user's own words in this request ask for a plan review or stress-test (a `/planning:plan review` re-plan, or a request to run numbered steps, is not such a request); `plan_stress_test` (Step 3) `devils-advocate` for the draft's mode skips it; `reviewer` or `both`, or the `verification` level `strict`, runs it; under `auto` it runs when the Step 3b blast radius is MEDIUM or higher, any stress-test trigger matches, or the user asks for a plan review or stress-test (here a `/planning:plan review` re-plan counts as asking), and is skipped otherwise. A skip is stated, never filled by the producing thread self-attacking the plan inline. A change skipped under the one-sentence rule (Purpose) has no plan to review.
- **Hard-to-reverse decisions escalate early**, regardless of confidence, before dependent plan work is authored. Below-bar judgment calls go to an interview round before the plan locks.
- **Agent teams.** Route a phase to an agent team only when the parallel-safe workers must message each other and agent teams are enabled; otherwise use sub-agent workers or sequential. Disjoint file ownership between teammates is mandatory; for why, see [agent teams: avoid file conflicts](https://code.claude.com/docs/en/agent-teams#avoid-file-conflicts).

### Step 4.7: Outcome gate (before Step 5. Verify the PLAN, not a recap)

Before presenting at Step 5, persist the composed plan as a **draft** to `<memory_dir>/<topic-slug>/PLAN.md` (default `.work/`; the final-persist step updates the same file after approval and applies `plan_store`; the draft is never published). Read [context/outcome-gate.md](context/outcome-gate.md) now and run every check against the draft artifact (not a holistic recap): `check-plan-outcome.sh`, `check-plan-citations.sh --commit HEAD`, and the reading and interview-ledger checks (`check-open-questions.sh` when a ledger exists). Any FAIL → fix the PLAN before presenting.

This self-check does not replace the human approval at Step 5; the user is the terminal gate.

**The gate does not vanish when no human is present.** On an unattended run (a routine, a dispatched worker, any session with nobody to answer), approval proceeds only under a standing mandate that covers this plan, recorded in PLAN.md's `Approval:` line: the mandate, who granted it and where, and the review surface that stands in for the human (for example the PR). With no such mandate, stop here and report the plan as unapproved. Listed changes stay uncleared either way ("Plan changes after the Brief", its "Unattended run" bullet). The default run above does not look for the `Approval:` line; the final persist step checks it with `--approval-only`.

### Step 5: Present for Approval

The plan is a proposal, not a commitment. The user approves, modifies, or rejects it before execution begins. Unattended approval follows the Gates rule above.

Read [context/present-approval.md](context/present-approval.md) when presenting for approval, handling a pasted `page-input` block from a plan view, or running post-approval steps. It holds the 8-item presentation checklist (plan, blast radius, Reviewer/stress-test line, execution shape, displaced answers and new external effects, Decisions made table, explicit approval request, and 2–4 pre-drafted one-line revision replies), tweak-likelihood-first order, the interactive plan view (`build-view.mjs`, `rendered-view.md`, `templates/plan-view.html`), `AskUserQuestion` vs prose for stress-test alternatives, the post-approval branch-name check against the consumer's branch convention, and the implementation handoff.

Values that spoke uses, resolved here: `<plugin-root>` is `${CLAUDE_PLUGIN_ROOT}`; `medium` is `${user_config.medium}`; `use_ask_user_question` is `${user_config.use_ask_user_question}`. An unexpanded or empty value means unset (for `use_ask_user_question`, off; for `medium`, pass `""`).

Step 5, the approval gate, is placed with the gates above so a compaction re-attach keeps it. The approval gate is the point.

### Steps 1 to 4.6: the create route

Full planning and plan-from-a-map run Steps 1 to 4.6 before Step 4.7: read [context/create.md](context/create.md) now and follow it, in order: Step 1 (Prerequisite Check), Step 2 (Formulate the Plan), Step 3 (Plan Stress-Test), Step 3b (Assess Blast Radius), Step 4 (Formal Stress-Test and Research-Iterate), "Plan changes after the Brief", Step 4.5 (Execution-Shape Analysis) and Step 4.6 (Tag unilateral decisions). `review`, `close-out` and `ready` skip it.

Step 2 starts with "Ground in consumer standards": the binding's Resolution ladder in [`${CLAUDE_PLUGIN_ROOT}/reference/standards-contract.md`](${CLAUDE_PLUGIN_ROOT}/reference/standards-contract.md), and its "Guidance layer (every rung)".

Values that spoke uses, resolved here: `<plugin-root>` is `${CLAUDE_PLUGIN_ROOT}`; `time_units` is `${user_config.time_units}`; `phase_order` is `${user_config.phase_order}`; `scaffold_stubs` is `${user_config.scaffold_stubs}`. An unexpanded value means that user layer is unset.

## Boundary, built-in `/plan` command and `Plan` agent

Read [context/plan-mode-and-boundaries.md](context/plan-mode-and-boundaries.md) when operating inside built-in plan mode (scoping confirm vs substantive `/planning:interview` rounds outside plan mode), inspecting `native_suggestions` layer resolution, or deciding between this skill, built-in `/plan` ([reference/native-plan.md](reference/native-plan.md)), and the built-in `Plan` agent ([reference/native-plan-agent.md](reference/native-plan-agent.md)).

### Native suggestions

Resolved `native_suggestions` (a line naming a dropped layer is reported as is): !`node "${CLAUDE_PLUGIN_ROOT}/scripts/setting.mjs" get native_suggestions --user '${user_config.native_suggestions}' || echo "native_suggestions unresolved (exit $?)"`

Make the Step 2 plan-mode suggestion and the `/plan` offer below only when that line prints `on`; when it prints `off` or no value, skip both and write nothing in their place, not even a note that they were skipped or why; under `--unattended`, write only the Withheld line below.

### Routing

Where Step 2 suggests plan mode (Medium or Large, full planning or plan from a map, not `review`/`close-out`), offer `/plan` to the person when `native_suggestions` is `on`: If /plan is available in your session (gate basis: the records in [reference/native-plan.md](reference/native-plan.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run it alongside this skill (other ways to switch modes: [Switch permission modes](https://code.claude.com/docs/en/permission-modes#switch-permission-modes)). Prefer this skill for the plan itself. When `--unattended` is passed, omit the offer, write `Withheld suggestion (unattended): /plan`, and do not ask. Mutation gate: this skill never enters or toggles plan mode on the person's behalf, and a dispatched `Plan` agent never writes PLAN.md.

## Plan Review Mode

Read [context/review-mode.md](context/review-mode.md) when invoked with `review`. It holds the review procedure, the re-plan branch for a review invoked after an implementation divergence, and how review differs from `/planning:devils-advocate`.

## Final step: persist the approved plan for handoff

After the user approves in Step 5, read [context/handoff.md](context/handoff.md) and follow it: update the draft `<memory_dir>/<topic-slug>/PLAN.md` with approval-round changes and its `Approval:` line, clear every replied `superseded-by-plan` row via `round.sh resolve` (requiring exit 0 from `check-open-questions.sh` when a ledger exists and from `check-plan-outcome.sh --approval-only <PLAN.md>` before handoff), resolve `plan_store` (`local` vs `tracker`) and `plan_reader` (`step-by-step`, `standard`, `guardrails`), follow [templates/plan-md-anatomy.md](templates/plan-md-anatomy.md) and mid-flight pivot rules, and recommend starting implementation in a fresh session. Write the plan even for small changes; only the one-sentence skip (Purpose) writes none.

Values that spoke uses, resolved here: `<plugin-root>` is `${CLAUDE_PLUGIN_ROOT}`; `plan_store` is `${user_config.plan_store}`; `plan_reader` is `${user_config.plan_reader}`. An unexpanded value means that user layer is unset.

**Close-out (PR time).** Read [context/close-out.md](context/close-out.md) when invoked with `close-out`. It holds the three-step procedure, the ADR handoff to `/architecture:adr` (if enabled), and the spec-container ship ritual.

## What This Skill Does Not Do

- **Does not replace `/planning:devils-advocate`**. It decides when to invoke it, based on blast radius and `plan_stress_test`
- **Does not replace research**. It uses research findings as input and may trigger more research in Step 4
- **Does not replace built-in plan mode**, a permission mode; the two complement each other
- **Does not write code**. Execution is a separate stage
- **Does not block execution or make decisions**. It structures the decision and gates on user approval; the user can always override

## Next

- The approved plan is built inline by one session: /implementation:implement.
- The execution shape routes phases to worker subagents: /implementation:implement-dispatch.
- The plan holds more than one independently shippable ticket, or a later session, an AFK lane or another person picks it up: /work-items:decompose.

## Gotchas

- **The Step 3 reviewer brief is the lever, not the step.** If the user finds a gap in 5 seconds that the fresh-context reviewer missed, tighten the reviewer brief rather than adding an inline self-critique
- **Don't skip the prerequisite check.** Plans built without exploration miss existing patterns; plans without research repeat solved mistakes
- **Scale the plan to the task.** A 50-line plan for a typo fix is over-engineering; a 3-bullet plan for a cross-cutting refactor is under-engineering
- **Don't confuse this skill with built-in plan mode.** If a user types "plan this", they want the discipline, not the permission mode
- **Research-iterate has a ceiling.** 3 iterations max before escalating to the user. If 3 rounds can't resolve it, the approach may need to change, not just the evidence
- **The plan is a proposal.** Never start executing without user approval
- **Never browse the plugin's own folder.** Open a plugin file only at the path this skill names, and run only the plugin scripts it names. Never list, search or `cd` into the plugin root, and never read its `evals/`. Open a plugin file with the Read tool, never `cat`, `sed` or `grep`, and run each command as its own Bash call, never joined to another by `;`, `&&` or a loop: this plugin's own-folder gate denies the whole call when any part of it reads the plugin folder
- **Step 4.5 (Execution shape) is default on for ≥2-phase plans.** Skip explicitly only for single-phase plans or trivial fixes, stated in one line
- **Open Decisions resolved before the plan body is authored.** Surfacing them mid-plan-body forces re-iteration during Step 5
- **Sanity Check criteria are mechanically verifiable.** Write the exact command a reviewer would run (grep, Read assertion, build/test exit)
