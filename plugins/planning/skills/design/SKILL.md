---
description: "Resolve design decisions (types, contracts, package topology, module boundaries) in rounds before /planning:plan as design artifacts. Use: 'design this', 'type modeling', 'figure out the abstractions', 'model this domain', 'what should the types look like', 'how should I structure this', 'where do the module boundaries go', design space. Not for friction: /architecture:improve; gate: /planning:design-handoff."
argument-hint: "[library|module|data|integration|system] [status|thread <name>|discuss|terminology|handoff]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: design
  summary: Resolve types, contracts, and module boundaries before planning
---

# Design

**Arguments.** `[library|module|data|integration|system] [status|thread <name>|discuss|terminology|handoff]`. e.g., /planning:design library, /planning:design module, /planning:design status, /planning:design discuss,
/planning:design handoff

## Variables

Arguments: `$ARGUMENTS`. Spoke placeholders: `<plugin-root>` is `${CLAUDE_PLUGIN_ROOT}`, `<project-root>` is `${CLAUDE_PROJECT_DIR}` (unexpanded or empty means unset). User config values for this skill and its spokes (never put a `${user_config.*}` string in a shell command): `time_units` is `${user_config.time_units}` (unexpanded means unset); `medium` is `${user_config.medium}` (empty or unexpanded means unset); `scaffold_stubs` is `${user_config.scaffold_stubs}` (unexpanded means unset); `use_ask_user_question` is `${user_config.use_ask_user_question}` (unexpanded or empty means off).

## Purpose

Design answers what before `/planning:plan` answers how: types, boundaries and package topology the user has validated through discussion. Exploration maps existing code, research gathers external
facts, this skill turns both into a design. When the problem is still rough and no approach is
chosen, diverge first via `/planning:brainstorm` (cheapest→most-ambitious candidates, user
reacts), then design the direction that resonated.

**Level this skill decides: interfaces and contracts**, the types, boundaries and module shapes
other code depends on; behavior is the interview's Brief, and files and symbols are
`/planning:plan`'s.

Depth scales to the work:

- Single-file fix (Tier C) → early-exit: write PLAN.md's `## Design` section as the one line
  `No design needed: <reason>` (create PLAN.md holding that section alone when it does not exist),
  then hand off to `/planning:plan`. No other file and no `/planning:design-handoff`
- New module → light-form (1-2 discussion rounds, basic type sketch)
- Large library or system → full-form (multiple sessions, all phases, all artifact types)

The stage always runs; early-exit is a valid outcome. **Gate artifact:** a Tier C early-exit's
is that `## Design` line; a light Tier B early-exit must produce `design-resolution.md` in the topic's design slice
(`<memory_dir>/<topic-slug>/design/`, default `.work/`) so `/planning:plan`'s prerequisite check
can verify the gate without conversation memory.

### design-resolution.md (Tier B early-exit artifact)

```markdown
---
outcome: early-exit
tier: B
reason: <one line, e.g. one new value type, localized contract tweak>
---

Required: the type sketch, inline or as a link to type-inventory.md.
/planning:design-handoff quotes it into PLAN.md's `### Contracts`.
```

## Gates

These hold after a compaction re-attach. Later sections say how to carry them out.

- **Collaborative always.** Never autonomously decide design. Ask in frontier rounds (Key
  behaviors).
- **Abstract is never the agent's pick.** A variation-point verdict of abstract comes only from the
  user: interactively ask, recommending contain; unattended, apply contain and record the question
  as a human decision. Full rule:
  [`${CLAUDE_PLUGIN_ROOT}/reference/variation-points.md`](${CLAUDE_PLUGIN_ROOT}/reference/variation-points.md)
  "Autonomy".
- **Every recommendation carries a `Basis:` line**: `verified` with the `file:line`, tool output,
  or URL it rests on, or `judgment` (non-consequential only). A consequential one (cross-repo,
  shared infrastructure, irreversible, or security) is grounded before it is presented; one
  research cannot settle is withheld, recorded as a `deferred` thread whose research tag names
  the evidence that would settle it.
- **A quality requirement the Brief records is settled.** A `Quality requirement:` line under
  `### Constraints` (or a `target assumed` line) is an input: design to it, cite it, and never ask
  it again, nor a question that narrows it (what a latency target measures, what a logging rule
  allows). Where its wording leaves a gap, design to the plainest reading and state it with its
  `Basis:` line. Full rule: [`reference/design-defaults.md`](reference/design-defaults.md)
  "Quality requirements (NFRs)".

## Action Router

Parse `$ARGUMENTS` for scope and action:

| Argument | Action |
|----------|--------|
| *(empty)* | **Auto-detect**. Read the PLAN.md Brief + conversation to determine scope and phase. Resume if design artifacts exist. Ask if ambiguous |
| `library` | **Library/API design**. Packages, types, contracts, dependency graph |
| `module` | **Module design**. Domain model, boundaries, contracts. Suggest a domain-event workshop (e.g. EventStorming) when the environment provides one |
| `data` | **Data model design**. Entities, relationships, schema decisions |
| `integration` | **Integration design**. Cross-system contracts, sequence flows, error handling |
| `system` | **System design**. Components, communication patterns, deployment topology |
| `status` | **Status report**. Resolution state per thread and question |
| `thread <name>` | **Deep-dive**. One design thread |
| `discuss` | **Discussion round**. Systematic gap-finding across all artifacts |
| `terminology` | **Naming review**. Cross-cutting naming pass over the full type inventory: [`actions/terminology.md`](actions/terminology.md) |
| `handoff` | **Handoff gate**. Delegates to `/planning:design-handoff` (see "Handoff gate" and [`actions/handoff.md`](actions/handoff.md)) |

## Phases

Phases may interleave. Track which have produced artifacts and which have open questions.

All artifacts live in `<memory_dir>/<topic-slug>/design/` (default `.work/`), never committed;
`/planning:plan`'s gate reads the gate files (`design-threads.md`, `design-resolution.md`) from
there. Placement:
[`${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`](${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md).
`/planning:design-handoff` writes the durable content (module layout, contracts, variation
verdicts, conventions followed) into PLAN.md's `## Design`, the copy that reaches the plan, the
implementer's brief, and the pull request body or linked issue where PLAN.md is published. Derive
`<topic-slug>` from the task or branch name (`git branch --show-current`; the task alone when that fails), kebab-case, ≤40 chars, shared with `/planning:interview` and `/planning:plan`. Skip
artifact creation for read-only actions (`status`).

### Phase 1: Problem Space Decomposition

Read the Brief's `### Problem` before decomposing; absent, start from the `Problem`, `Intent (why,
in the user's words)` and `Chosen direction` lines of `<memory_dir>/<topic-slug>/brainstorm.md`'s
`## Handoff` block when it exists; with neither, establish it:
[`${CLAUDE_PLUGIN_ROOT}/context/problem-framing.md`](../../context/problem-framing.md) (`time_units`
from `Variables`).
Then read the consumer's standards whose `Applies when` matches the design's concerns, resolved through the "Resolution ladder" section of [`${CLAUDE_PLUGIN_ROOT}/reference/standards-contract.md`](../../reference/standards-contract.md), and list each one applied under conventions followed. Read guidance through the binding's "Guidance layer (every rung)" paragraph: advice below every standard.

Run the broad capability scan and existing-code target-shape check per
[`context/problem-space.md`](context/problem-space.md). Produce: `capability-matrix.md` (library
scope) or equivalent per scope.

### Phase 2: Design Threads

Identify cross-cutting decisions affecting multiple capabilities; name options with tradeoffs and
mark each thread **resolved**, **directional**, or **deferred** (with rationale + research tag).
Read [`context/design-threads.md`](context/design-threads.md) for the **two-candidate step**
(optional `/prototype:explore-directions` (if enabled) or
`/prototype:pressure-test observe` (if enabled)), **trigger-based threads** (round one names every triggered thread: **Shared-state**,
**Tenancy posture**, **Refactoring posture**, and **Test-seam posture**, where test-seam holds for any
testable feature), the **variation-point pass** (always for `integration`/`module`/`system`;
default contain for external integrations;
[`${CLAUDE_PLUGIN_ROOT}/reference/variation-points.md`](${CLAUDE_PLUGIN_ROOT}/reference/variation-points.md)),
and **collaborative canvas mode** (`/visualization:visualize` (if enabled)).

Produce: `design-threads.md`

### System-scope steps

`system` scope only: read [reference/system-scope.md](reference/system-scope.md) "System-scope steps".

### Phase 3: Type Modeling

Apply [`reference/type-discipline.md`](reference/type-discipline.md) and read
[`context/type-modeling.md`](context/type-modeling.md) before writing `type-inventory.md`: sketch
consumer call sites before naming types, let busiest-path operations set structure, curate resolved
domain terms via `/domain-driven-design:ubiquitous-language curate` (if enabled), and close with
the 3-stop audit (where made, what it holds, where read).

Produce: `type-inventory.md`

Once type modeling stabilizes, run the `terminology` action
([`actions/terminology.md`](actions/terminology.md)) over the whole inventory; per-type naming
during modeling does not replace it.

### Phase 4: Package/Module Topology

- Package or module structure with dependency graph
- What goes where (abstractions vs implementation vs service defaults)
- Adapter surfaces (infrastructure boundary)
- Dependency direction enforcement per the project's declared layer rules

When the work adds, splits, merges or moves a module or its interface, invoke
`/architecture:principles` (if enabled) via the Skill tool before writing the topology, and name
modules, interfaces, seams and adapters in its terms. For modules that already exist, name
`/architecture:improve` (if enabled) as the step that finds which ones to reshape; this skill scans
no code. When the architecture plugin is not enabled, say once that it would supply the
module-design vocabulary and the friction scan, and proceed from
[`design-principles.md`](${CLAUDE_PLUGIN_ROOT}/reference/design-principles.md).

Produce: `library-topology.md` (library scope) or equivalent per scope. Optional HTML topology view
rules: [`context/working-rules.md`](context/working-rules.md) "Optional topology view".

### Phase 5: Discussion Rounds

Each round:

1. Read any design artifact not already in context or changed since you last read it.
2. Record as design threads: underspecified types, missing contracts, boundary friction, pattern
   concerns, and design-default gaps (configurability, extension axes, observability,
   testability).
3. Present findings ordered by tweak likelihood (the presentation default `/planning:plan` Step 5
   documents): public contracts, data shapes, and user-facing surfaces lead; settled-looking
   mechanical threads sit at the bottom. Order only; thread dependencies still govern what can
   resolve when. Drop any question that re-opens or narrows a quality requirement the Brief records
   (Gates); state the reading you designed to instead.
4. For each project-wide principle discussion surfaces, hand mechanism choice to
   `/corrections:codify "<the principle>"` (if enabled). Never write a rules file directly. Full
   rule and fallback when the `corrections` plugin is not enabled or codify stops:
   [`context/working-rules.md`](context/working-rules.md) "Codify rules when discovered".

Continue until no new gaps surface, then run the `handoff` action.

## Lifecycle and reversibility

Skip on early-exit, `status`, or trivial single-file work. Otherwise make the door calls, slice
and subdomain investment the bar sets in [`reference/reversibility.md`](reference/reversibility.md).
At `prototype`, call no decision a door: say in round 1 that reversibility is deferred, and
record the thread it names.

The round that first calls a decision a one-way door recommends, in that question, an ADR once
the thread resolves: `/architecture:adr` (if enabled), otherwise one the person writes.

## Handoff gate (`handoff` action)

Invoke `/planning:design-handoff` via the Skill tool. It is the only gate implementation: it checks
`design-threads.md` (or the `design-resolution.md` early-exit artifact) and on PASS emits the
plan-ready summary and resume prompt. This skill carries no gate criteria of its own; criteria changes land in
`/planning:design-handoff` only.

Read [`actions/handoff.md`](actions/handoff.md) before invoking the gate to resolve `scaffold_stubs`
(and emit `## Stub scaffold` when `true`) and, on PASS, offer the interactive design view built via
`build-view.mjs`.

## Scope-specific artifacts

| Scope | Primary artifacts | Typed artifact | Dialect |
|-------|-------------------|----------------|---------|
| `library` | capability-matrix.md, type-inventory.md, library-topology.md, design-threads.md | none | none (no typed artifact, so no scope label) |
| `module` | domain-model.md, module-boundary.md, contracts.md, design-threads.md | none | none (no typed artifact, so no scope label) |
| `data` | entity-relationships.md, schema-decisions.md, design-threads.md | `entity-relationships.md` | mermaid `erDiagram` by default; DBML when `diagram_dialect.data` resolves to `dbml` |
| `integration` | contract-spec.md, sequence-flows.md, design-threads.md | `sequence-flows.md`, `contract-spec.md` | mermaid `sequenceDiagram` for the flows; an OpenAPI 3.1 sketch for the contract spec |
| `system` | component-map.md, communication-patterns.md, design-threads.md | `component-map.md`, and only when `diagram_dialect.system` names a dialect | a C4 container view in LikeC4 or C4-PlantUML, never Mermaid's [C4 diagrams](https://mermaid.js.org/syntax/c4.html#c4-diagrams) |

`design-threads.md` is common across all scopes.

### Typed artifacts: dialect and scope label

For a scope whose row names a typed artifact, read [`${CLAUDE_SKILL_DIR}/reference/typed-artifacts.md`](reference/typed-artifacts.md). Its `<plugin-root>` is `${CLAUDE_PLUGIN_ROOT}` and its `<project-root>` is `${CLAUDE_PROJECT_DIR}` (unexpanded or empty means unset).

## Key behaviors

- **Frontier rounds, grounding, and session flow.** Surface every open thread whose prerequisites
  are settled in the same numbered round, each with a recommendation. Read
  [`context/working-rules.md`](context/working-rules.md) for `AskUserQuestion` rendering, grounding
  steps, self-answer before asking, status tracking, incremental writes, dependency order, resume
  from prior state, and adjacent-skill suggestions.
- **Codify rules when discovered.** Route project-wide principles immediately to
  `/corrections:codify "<the principle>"` (if enabled), handing it the choice of mechanism (never
  write a rules file directly); fallback when unavailable or stopped:
  [`context/working-rules.md`](context/working-rules.md) "Codify rules when discovered".
- **Design defaults (non-trivial scopes only).** For `library`, `module`, `data`, `integration`,
  and `system` scopes, when discussion touches configurability, extension points, observability,
  or testability, open a design thread for it. Extension points start from the Phase 2
  variation-point pass. Skip on early-exit, `status`, or trivial single-file work. Apply
  [`reference/design-defaults.md`](reference/design-defaults.md) first (quality bar, consumer
  standards, the Brief's quality requirements, generalize-now-or-wait, per-tenant configurability
  as vendor guidance), then recommend from every principle
  [`design-principles.md`](${CLAUDE_PLUGIN_ROOT}/reference/design-principles.md) lists.
- **Never browse the plugin's own folder.** Open a plugin file only at the path this skill
  names, and run only the plugin scripts it names. Never list, search or `cd` into the plugin
  root, and never read its `evals/`. Open a plugin file with the Read tool, never `cat`, `sed` or
  `grep`, and run each command as its own Bash call, never joined to another by `;`, `&&` or
  a loop: this plugin's own-folder gate denies the whole call when any part of it reads the
  plugin folder.

## What this skill does not do

- **Implementation planning**: `/planning:plan` (phases, sanity checks, file-level work items)
- **Code writing**: the implementation stage
- **External research**: the research capability; this skill synthesizes its results
- **Diagram craft**: this skill selects the dialect; layout and idiom route to
  `/visualization:visualize` (if enabled), else the plainest correct form is emitted
- **UI/UX design**: user research, flows and information architecture are
  `/user-experience:shape` (if enabled); look and response are `/user-interface:design` (if enabled)
- **Domain event workshops**: an EventStorming-style capability; this skill may suggest it within
  module design
- **Product intent**: `/planning:prd` (problem, users, success metrics)
- **Intent contract**: `/planning:interview` (goal, constraints, acceptance criteria)

## Next

- Design finished: /planning:design-handoff, which gates it and writes PLAN.md's `## Design` for the plan.
- The contract is a UI component's props API (parts, variants, controlled state): /user-interface:design.

## Related

- Scanning existing code for module friction: /architecture:improve.
- Recording a one-way-door decision: /architecture:adr.
- Exploring UI layout variants for a thread: /prototype:explore-directions.
- Testing competing logic variants: /prototype:pressure-test.

## See also

- [`context/composition.md`](context/composition.md): relationship table for adjacent skills before, during, and after design.
