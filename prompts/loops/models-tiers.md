# Models and effort pins: tiers

## Models

Launch each lane with an explicit `--model`. It applies to that session
only, so a global default is left undisturbed. Aliases, never dated model
IDs. The alias tracks the current recommended model and a pinned ID rots.

Each role below names a capability tier. The alias each tier binds, and the
reason for each binding, live in the loop-lane convention's
[tier table](../../docs/contracts/loop-lane/README.md#3-capability-tiers)
and [Alias binding](../../docs/contracts/loop-lane/README.md#alias-binding);
read them there rather than from this file.

- **Worker lane root: strong tier.** The orchestrator in the convention's
  coordinator shape: it plans and coordinates (snapshot, admission gate,
  dispatch, telemetry upsert), and the dispatched workers execute.
- **Merge lane root: strong tier.** The same coordinator shape: it
  partitions the rungs and decides, and dispatched workers do the fixing.
- **Attended queue: strong tier.** Human in the loop, and where
  classification proposals are made.
- **Dispatched implementers: strong tier.** A phase the plan routes `sonnet`
  as well-scoped goes to `scoped-implementer` on `sonnet` instead.
- **Conflict and security subagents: frontier tier**, which babysit-loop
  requires for conflict workers unconditionally.
- **No `haiku` dispatch.** The convention admits it nowhere in these lanes,
  mechanical greps and log pulls included, on the four grounds listed under
  [Alias binding](../../docs/contracts/loop-lane/README.md#alias-binding):
  the reviewer floor, early stop and unverified completion, over-refusal, and
  the provider alias.

**The implementer tier is enforced structurally in the dispatch agents'
frontmatter.** `/implementation:implement-dispatch` dispatches workers and
phase verifiers as the `implementation` plugin's `implementer` /
`phase-verifier` agents, whose `model` frontmatter binds the strong tier's
current alias, so the worker-lane root's model does not decide the
implementer's. `/work-items:work` lets its session fix a PR itself only on
the strong tier or above; a fix it dispatches rides the same agent surface. How that frontmatter ranks against
a per-invocation `model` and operator overrides is set by
[Choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model).
**As of:** 2026-10-02. **Recheck trigger:** that section changes the order.

Two consequences of that order:

- **Overrides remain per-dispatch duties.** The frontmatter binds only the
  default: security-surface work and conflict workers still take an
  explicit per-invocation frontier-alias override. The worker-lane body in [worker-lane.md](worker-lane.md)
  carries only those overrides, not a per-dispatch binding for the capability tiers the
  agent frontmatter already enforces. The merge-lane body ([merge-lane.md](merge-lane.md)) additionally keeps its
  `opus` binding for CI fixes, review-comment work, and judgment calls:
  babysit dispatches do not route through `implement-dispatch`, so no
  agent frontmatter covers them.
- **Never set `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` for a lane, and leave
  `CLAUDE_CODE_SUBAGENT_MODEL` unset.** The lane relies on the frontmatter
  bindings and deliberate per-dispatch overrides deciding each dispatch, and
  on a dispatch that names neither landing on the lane root's model. For what
  each variable overrides, see the Basis links below.
  - **Claim:** decline `CLAUDE_CODE_SUBAGENT_MODEL_FORCE` on every lane.
  - **Basis:** <https://code.claude.com/docs/en/env-vars> and
    <https://code.claude.com/docs/en/sub-agents#run-every-subagent-on-one-model>.
    The variable forces one model onto subagents, teammates, and workflow
    agents and ignores per-spawn and definition `model` values.
  - **As of:** 2026-09-28.
  - **Recheck:** that env-vars row stops ignoring definition and per-spawn
    `model` values.

Launch effort pins (`--model opus --effort medium` for worker and merge lanes, `high` for attended queue) live in [Launch effort pins](loop-lane-prompts.md#launch-effort-pins).

The frontier tier stays `opus` on every lane root until the owner decides the
Fable rung; binding it to Fable then means `fable`, since `best` names the same
model as `opus` from Claude Code v2.1.321
([model config: version history](https://code.claude.com/docs/en/model-config#version-history),
as of 2026-11-09; recheck when that table changes what `best` resolves to).
Do not drive the headless text form
`/advisor`, `/advisor <model>`, or `/advisor off` from a lane prompt: any
advisor pairing is a settings value fixed at launch.

Continue: [models-effort.md](models-effort.md).
