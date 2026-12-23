# PLAN.md anatomy

The skeleton of the PLAN.md file [`../SKILL.md`](../SKILL.md) writes as a draft at Step 4.7 and
updates at its final step once the user has approved the plan, and the status-tag grammar that file carries from then on. This is the
PLAN.md *file* shape; the plan *body* template scaled by task size is a different artifact, at
[`../context/plan-template.md`](../context/plan-template.md).

**PLAN.md anatomy.** PLAN holds Brief + Design + Plan; per-phase status lives in the phase tags (`[TODO]` / `[DOING]` / `[DONE]`). The Brief is the spec: what to build and how to tell it is done. Design and Plan say how, each value has one section, and a later section points at an earlier one rather than restating it:

````markdown
## Brief
<the Brief `/planning:interview` writes, in its Brief template's shape, kept as written except for criterion ids added per ../context/plan-template.md "Criterion ids". It owns the Goal, the acceptance criteria and the open questions (`### Deferred questions`). With no interview: a minimal Brief (Problem, Goal with its three lines, Acceptance criteria, Out-of-scope) or one line `No Brief: <reason>`, per plan Step 1>

## Design
<written by /planning:design-handoff when the design gate passes; /planning:plan keeps it as written. Omit for work with no design stage>

### Module layout
<modules or packages, what goes where, dependency direction>

### Contracts
<interfaces, type shapes, signatures, typed-artifact blocks, quoted>

### Variation verdicts
<per variation point and axis the design considered: abstract now, contain now, or leave inline; the seam or containing module; the reason. Every external integration has a row>

### Conventions followed
<repository paths of the existing patterns, rules, and ADRs this design follows>

Net new: <each part with no existing pattern to follow, and why none fits; or `none`>
Challenges a pattern: <each existing pattern this design departs from or questions, its path, and the reason; or `none`>

## Plan

Citations checked at: <the full commit SHA check-plan-citations.sh printed as `commit=` at Step 4.7; every `path:line` in this file resolves at it>

### Behavior
- B1: <one observable claim, one sentence> (AC1[, AC2...])
- B<n>: <...>
Process criteria: <the criterion ids no behavior shows, e.g. a PR-body rule; omit the line when there are none>

### Acceptance criteria
<only when the plan adds criteria the Brief lacks: `- AC<n>: <criterion>`, numbered after the Brief's ids; omit otherwise>

### Load-bearing assumptions
<Assumption | Source | Falsifying check | Response if false: one row per Brief Captured assumption written `<assumption>: revisit if <trigger>` (not the Quality bar, Variation intent or override lines) and per assumption the plan adds; the check names a phase Sanity Check; the response is Minor, Moderate or Major>

### Prototype evidence
<Prototype | Evidence | Left unproven: one row per consumed prototype, from its durable note; evidence is the branch and commit SHA, or the local path with `not pushed: <reason>`. Omit when the plan consumes no prototype>

### Alternatives Considered
<Alternative | Why rejected | Switch condition>

### Risks and Mitigations
<Risk | Likelihood | Impact | Mitigation>

### Decisions made (gate-passed)
<Decision | What it changes in the plan | Basis (evidence) | Source, per ../context/tag-decisions.md "Presentation contract"; a deferred Brief question the plan resolved has Source `deferred Q<N>`>

### Phase 1: <name> [TODO]
**Satisfies:** <the acceptance criterion ids this phase satisfies, e.g. AC1, AC3; per ../context/plan-template.md "Criterion ids">
**Delivers:** <the behavior ids this phase builds, e.g. B1; omit when the phase builds none>
<file-by-file changes, rationale, per-phase sanity-check criteria>

```shape <path>#<symbol>
<which code changes, as a call tree, shallow file tree or diff-shaped delta; per ../context/plan-template.md "Shape fences">
```

### Phase N: <name> [TODO]
<...>

## Blast radius
<LOW / MEDIUM / HIGH / CRITICAL with reasoning>

## Stress-test summary
<Step 4 output, or "Skipped: blast radius LOW or MEDIUM; Step 4 needs HIGH or CRITICAL or a user request", or "Skipped: `plan_stress_test` is `reviewer`">

## Execution shape
<Step 4.5 output, the only section that records it, each choice tagged `[EXEC-SHAPE]` per Step 4.6: the four-dimension table; Wave A/B shape with agent rosters, ALLOWED/FORBIDDEN scope-fencing tables, cost note and sequential fallback, or "fully sequential — phase X gates phase Y" one-liner; any sub-topic promotion; plus the per-phase routing table (Phase | Surface | Model | Attempts | Basis), Model one of sonnet / opus / frontier. Skipped for single-phase plans>

## Handoff to implementation

Approval: <attended: approved by <who> on <date>; unattended: standing mandate <which>, granted by <who> in <where>, review surface <e.g. the PR>>
Reader depth: <guardrails, standard or step-by-step, and the layer that supplied it; written at the first publish or paste>

### User-approval gates
<actions implementation must surface for confirmation before executing: any [FALLBACK] tags, any scope-expansion proposals, any mid-flight pivots that change acceptance criteria. At each gate, ask or stop + flag. An empty section is valid — small tasks may have zero gates beyond the initial plan approval>

### Mechanical work
<commit boundaries and verification checkpoints. Standard implementation boilerplate — rarely needs user-specific override>
````

The skeleton's outer fence is four backticks so the `shape` fence inside stays quoted: a fence closes only on one at least as long as its opener, so quoting a fence takes a longer outer fence. The citation gate checks only an outermost `shape` fence.

`### Behavior` is the first `###` under `## Plan`; the outcome gate's `behaviors` criterion fails a plan with criterion ids whose `## Plan` does not open with it ([`../context/plan-template.md`](../context/plan-template.md) "Criterion ids"). The `## Plan` sections before the first phase take their bodies from [`../context/plan-template.md`](../context/plan-template.md) "Full Template". A smaller plan drops what its scale omits but keeps the assumptions table whenever the Brief captured any, and the prototype evidence section whenever it consumes a prototype.

PLAN.md has no open-questions section of its own. A question the plan raises is an Open Decision settled before the plan body (plan Step 1); a deferred question stays in the Brief's `### Deferred questions`: the plan resolves an `arbiter: /planning:plan` one with a "Decisions made (gate-passed)" row, and Step 5 asks the user to resolve each open `USER-RESERVED` one.

An early exit writes `## Design` as one line: `No design needed: <reason>`, or for Tier B the early
exit and its reason; a Tier B early exit adds a `### Contracts` subsection quoting its type sketch. `## Design` is how the design decisions reach a cleared session, a dispatched
worker's brief, and the published plan; the design directory itself is never published. A phase
cites the subsection it implements rather than paraphrasing it.

Advance the phase tag (`[TODO]` → `[DOING]` → `[DONE]`) as implementation completes each phase. The tags are what a resuming session reads to know where to continue.

## Reader-depth renders

The copy published to the work item or pasted into the pull request carries the depth
`plan_reader` resolves ([`../context/handoff.md`](../context/handoff.md) "Reader depth"). `step-by-step` publishes
PLAN.md itself. A reduced depth writes a derived file beside it, `PLAN.<depth>.md`, rebuilt from
PLAN.md before every publish and never edited by hand; PLAN.md stays whole. The derived file holds,
in order:

1. One line naming the depth and its reader, e.g. `Guardrails: follow these constraints; the steps are yours.` or `Standard: these constraints and the order of work; the details are yours.`
2. `## Brief` as PLAN.md has it. A pipeline intent check reads the published plan's Brief as the acceptance criteria, so no depth drops it.
3. `## Design` as PLAN.md has it, including `### Conventions followed` with its `Net new:` and `Challenges a pattern:` lines. With no `## Design` section: one line saying the plan has no design stage.
4. `### Behavior` as PLAN.md has it, its `Process criteria:` line included, so every depth shows what the change does.
5. `standard` only: `## Phase outline`, each `### Phase N:` heading copied as one line with its status tag.
6. The `Approval:` and `Reader depth:` lines, copied unchanged.

Sections are copied, never reworded, so the published copy cannot drift from the approved plan.
