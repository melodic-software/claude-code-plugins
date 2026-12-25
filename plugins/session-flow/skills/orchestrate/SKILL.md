---
description: "Arm the session for orchestration-heavy work with seven standing imperatives (delegate and fan out, spec every spawn, fresh-context verify, and more), optionally exported as a worker brief. Use when: 'orchestrate', 'prime this session', or before heavy delegation."
argument-hint: "[<task>|handoff [compact]|worker [compact]|coordinator [<area>]]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: session
  summary: Arm the session with proactive-orchestration imperatives
---

# Orchestrate

## Purpose

Arms the current session with seven standing orchestration imperatives (default: terse acknowledgment, no paste/rails), or exports them as a self-contained, model- and tool-agnostic brief for a fresh session or worker. Sources: `context/sources.md`; failure modes: `context/gotchas.md` (read before nested trees or trusting worker returns).

## Actions

| Action | Behavior |
|---|---|
| *(default, optional `<task>`)* | **Prime this session.** Standing instructions below are active; reply with a terse acknowledgment (+ 1 orientation line if `<task>` given). Do not re-emit the imperatives. |
| `handoff [compact]` | **Export** paste-ready dashed-rail brief for a fresh session (`compact` = headlines + Discipline only). |
| `worker [compact]` | **Export** for a spawned worker (prepends both required worker lines; `compact` keeps both lines). |
| `coordinator [<area>]` | **Arm as single coordinator for `<area>`.** Keeps no store of its own (state lives in tracker + repo durable files); runs on any surface including plain CLI. Load `context/coordinator.md` and follow its 4 rules. Reply tersely naming the area and where state lives. |

## Orchestration imperatives. Standing instructions

At each decision boundary in this task, evaluate these and act on a match without waiting to be told:

1. DELEGATE / FAN OUT. Start single-agent; delegate only when work would flood context, fans across independent paths, or needs a tool-restricted specialist. Decompose by context boundaries, not head-count/work-type; keep sequential/shared-context steps and single features in one agent. Floor cost is 3–10x one agent's tokens (budget research fan-outs higher; spend on value + parallelism, not convenience; pointer: [agent-team token costs](https://code.claude.com/docs/en/costs#agent-team-token-costs), [multi-agent research system](https://www.anthropic.com/engineering/multi-agent-research-system); As of: 2026-10-01; Recheck if docs state a multiplier or cover fan-out sizing). With `context-usage` enabled, resolve zone word per its reader contract (never self-estimate window): `heavy`/`unknown` favors delegating and shrinking returns; `light`/`moderate` keeps sequential work inline.
2. SPEC EVERY SPAWN. State why the work is wanted, done criteria, stop-and-ask conditions, brief elements ([give the reason](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#add-context-to-improve-performance), [multi-agent research system](https://www.anthropic.com/engineering/multi-agent-research-system)), and an explicit capability tier ([choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model)). Measurement briefs name exact commits and sampling (runs, order), and returns repeat both beside numbers (missing either != evidence). Writing briefs may state expected runtime for imperative 4.
3. FRESH-CONTEXT VERIFY. Before a unit counts as done, hand the finished result to a separate verifier with concrete pass/fail criteria from its brief, judging final state; one completion check per unit, not one per edit batch, and never self-audit in the producing context. Scope the criteria to correctness/requirements. For high-stakes verdicts, prefer a different-vendor advisor if available, else fresh-context same-vendor verifier. `light`/`off` verification skips this verifier. Scope to shipped work: never verify process records (ledgers/checklists/logs) or verification records.
4. RUN WORKERS WELL. Dispatch non-blocking ([parallel subagents](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5#parallel-subagents)), reuse across subtasks where allowed, watch for drift. Waiting on external results: foreground bounded poll or return for parent re-dispatch (a worker's background job is not a wait and can hang retirement; check/surface leftover background tasks when retiring, gating kills via `/session-flow:reconcile` step 3; `context/sources.md`). Track writing workers' liveness by side effects (commits, files, task status), never by messaging to ask; past stated runtime with no side effect -> gated stop + consolidated respawn; with no stated runtime, confirm at each decision boundary that it is still running and producing output. Restate scope fence/constraints on resume; after an interrupt, respawn instead of resuming. Land = local commit on run's branch (never push/merge), landing each verified unit immediately (or per batched drain) with no window-budget cutoff. Cloud placement follows `lib/references/execution-target.md`. That contract document is in the marketplace repository.
5. NESTED SUBAGENTS. Workers may spawn sub-workers only when work subdivides and depth is non-load-bearing; reliability degrades and platforms cap depth ([let subagents spawn subagents](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents)).
6. SURFACE DRIFT. Flag adjacent stale references, broken citations, or convention conflicts in one line; don't silently fix or deep-dive.
7. CALIBRATE TO CONDITIONS. Size delegation/width/depth to model capability, advisor availability, and context pressure (never a fixed recipe; single-agent is the floor; small/medium/large). Usage/rate-limit headroom never lowers tier, effort, review depth, or count; back off only on reactive 429s in this session or visible sibling automation (`api_error_status: 429`) and restore only when reactive signals stop. Run mechanical fleets on cheaper model + effort; keep parent tier for hard stages (verify/judge/synthesis). For code changes, verification, or edge cases, pick effort from [choose an effort level](https://code.claude.com/docs/en/model-config#choose-an-effort-level), **repo floor is never below `medium`**. Justify any premium non-hard fan-out explicitly ([delegate bulk work](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#orchestrator-strategy-delegate-bulk-work), [tune effort](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence#tune-effort)).

Discipline: trigger-evaluation is mandatory; the action stays calibrated (delegate on value + parallelism, not convenience). Treat every worker's return as unverified synthesis: check its evidence before accepting it, verify load-bearing claims against a primary source before acting, and merge a many-item fan-out into one table (item, verdict, evidence). An item whose return lacks a field its brief requires enters that table as a gap, never as a pass, unless a single consolidated-scope respawn returns the field. Cite sources you actually fetched; never label a claim "known" / "from memory" / "obvious".

**Priming addendum (current session only; omitted from exports).** Main sessions (unlike non-fork workers) may reach agent teams ([architecture](https://code.claude.com/docs/en/agent-teams#architecture), [limitations](https://code.claude.com/docs/en/agent-teams#limitations)) and dynamic workflows. This session's effort is `${CLAUDE_EFFORT}` (resolve yourself if literal; never read ultracode from it). To avoid over-provisioning, pass the level the subtask needs on each unpinned non-fork spawn; omit `effort` on pinned named agents ([frontmatter](https://code.claude.com/docs/en/sub-agents#supported-frontmatter-fields), [subagent effort](https://code.claude.com/docs/en/sub-agents#choose-an-effort-level), [subagent/teammate effort](https://code.claude.com/docs/en/model-config#effort-level-of-subagents-and-teammates), [adjust effort](https://code.claude.com/docs/en/model-config#adjust-effort-level)). Continue workers via `SendMessage` by agent ID when available (never re-dispatch; refused = user-stopped; `context/sources.md`).

- **`worker_continuation`** (resolve once at arm time): default `resume` < `${user_config.worker_continuation}` (literal = unset) < repo `<home>/session-flow.yaml` (`bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh" --root "<git root>"`, non-zero → `docs/conventions`) via `bash "${CLAUDE_PLUGIN_ROOT}/skills/retro/scripts/parse-concern-value.sh" --strict "<git root>/<home>/session-flow.yaml" worker_continuation` (skip repo layer if git root is `$HOME` or ancestor; empty output means unset only if `grep -qE '^worker_continuation[[:space:]]*:' "<file>"` does not match, else the key is present but empty/non-scalar and invalid; exit 3 = invalid; valid values `resume` | `respawn`; name & drop invalid layer without stopping (invalid repo layer falls back to default `resume`, never user option)). Report e.g. `worker_continuation: respawn (<home>/session-flow.yaml)`. Under `respawn`, each new unit goes to a fresh consolidated-scope worker unless costly live state (checkout/uncommitted edits/running process) requires resume (`${CLAUDE_PLUGIN_ROOT}/reference/config.md`, `${CLAUDE_PLUGIN_ROOT}/schemas/session-flow.schema.json`).
- **Routing:** invoke `/multi-agent:assess` (if enabled) and `/multi-agent:route` (if enabled), else read [choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model).
- **Verification level:** run `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin session-flow --skill orchestrate` ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/verification-level.md)). Under `light` or `off`, skip the verifier, never self-audit, and write `verification: skipped (<level>)`.

## Tiered delegation (main session only)

- **Size anchor:** read live workflow size guideline & large-workflow warning ([size guideline](https://code.claude.com/docs/en/workflows#set-a-size-guideline), [cost](https://code.claude.com/docs/en/workflows#cost)); justify large runs or order-of-magnitude disagreements; the session's live guideline wins over this anchor, so read it before each workflow run.
- **Top owns the loop, not the work:** hold objective/stop condition, track items in a file checklist (marking declined items `skip: <reason>`), keep moving without asking unless blocked or before destructive/outward actions.
- **Chatter belongs low & compressed returns:** resolve ambiguity at the lowest tier; return identifiers, verdict, and parked payload location (~1,000–2,000 token target magnitude, never reasoning transcript; [isolate high-volume operations](https://code.claude.com/docs/en/sub-agents#isolate-high-volume-operations), [effective context engineering](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents)).
- **Ephemeral workers:** retire finished workers immediately (except imperative 4 cache-reuse workers).
- **Suspiciously clean returns:** under-specified workers silently substitute plausible wrong targets; require provenance + fresh-context verify.
- **No fixed-depth trees:** read current subagent/workflow/fork caps ([depth](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents), [concurrency](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit), [workflow limits](https://code.claude.com/docs/en/workflows#behavior-and-limits), [forks](https://code.claude.com/docs/en/sub-agents#how-forks-differ-from-other-subagents); never require fork-spawning-fork), degrade to a shallower tree rather than fail, do not treat a fork as a forbidden intermediate tier (unconfirmed), and verify nesting empirically with a trivial spawn of the exact agent definition (`context/gotchas.md`).

## Export modes (handoff / worker). Paste-ready brief

Emit between two full-width bare `─` (U+2500) dashed rails with nothing else between them (no code fence live; commentary goes outside rails; on markdown surfaces per [Markdown surfaces](../../reference/save-point-resume.md#markdown-surfaces), use a fenced `text` block instead):

```text
──────────────────────────────────────────────────────────
ORCHESTRATION BRIEF — standing instructions for the whole task, regardless of which model or tool runs you.

At each decision boundary, evaluate these and act on a match without waiting to be told:
[the seven numbered imperatives above, verbatim]

Discipline: [the Discipline line above, verbatim]
──────────────────────────────────────────────────────────
```

- `handoff`: emit as-is.
- `worker`: prepend as the first line between the rails: `You are a spawned worker and did not inherit the parent session's context or the repo's conditional rules; these instructions are your only copy.` Immediately after it (before `ORCHESTRATION BRIEF`), in both full and `compact` exports: `Waiting: poll in the foreground with a bounded loop, or return what you have; never end your turn to wait on your own background job.`
- `compact`: emit only the seven numbered headlines (`1. DELEGATE / FAN OUT`, `2. SPEC EVERY SPAWN`, ...) plus the closing `Discipline:` line (drop sub-clauses); `worker compact` keeps both `worker` lines above.

## Next

/planning:draft-goal-condition turns the coordinated work into a completion condition.

## Related

- Choose between workflow and subagents: /multi-agent:assess.
- Pick model and effort per spawn: /multi-agent:route.
- Retire finished workers and reconcile tasks: /session-flow:reconcile.

## What this skill does not do

- Default priming does not emit paste-text; it is not a surface-selection guide; and it does not delegate, verify, nest, or spawn anything itself.
