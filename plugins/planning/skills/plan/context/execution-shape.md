# Execution shape

Read for a plan with two or more phases, at Step 4.5. A single-phase plan never needs it.

## Execution-shape analysis

Step 4.5 loads this section. For plans with ≥2 phases. Single-phase plans and trivial fixes skip this section entirely; skipped = all-main-session execution, stated in one line. The hub states the agent-team routing rule and the early-escalation rule; this is the analysis.

**Analysis steps:**

1. **File-overlap matrix**. For each phase pair (i, j), check whether their ALLOWED file lists intersect. Zero overlap = parallel-safe candidate
2. **Dependency graph**. Explicit (Phase A produces output Phase B consumes; Phase A's contract change is cited by Phase B's Sanity Check) + implicit (semantic-source-before-mechanical-execution; sweep-before-detector-activation)
3. **Identify Wave A (parallel-safe set)**. Largest subset with zero file overlap and no inter-phase dependencies
4. **Identify Wave B+ (sequential)**. Phases blocked by Wave A outputs
5. **Recommend shape**. Recommend parallel when ≥2 phases are parallel-safe and the saving is material (roughly ≥100 LOC of independent work). Otherwise document sequential as the default. Sequential remains a valid choice even with opportunity present
6. **Author scope-fencing tables**. For each parallel agent: ALLOWED files (whitelist) + explicit FORBIDDEN (PLAN.md, other agents' territory) per "Scope-fencing tables" below
7. **Surface the cost**. Parallel agents multiply token usage; state "N agents parallel vs sequential" so the user picks consciously
8. **Document sequential fallback**. An explicit path back to sequential ordering if parallel orchestration fails (scope-fence violation, concurrent-edit race, an agent reports it cannot complete)
9. **Assign per-phase execution surface and model**. Give each phase a routing row (`Phase | Surface | Model | Attempts | Basis`), with `Attempts` blank (one attempt) or `multi-shape` per "Per-phase routing table" below: main-session for judgment-heavy or tightly-coupled work, sub-agent worker for mechanical or file-disjoint volume work, agent team for parallel-safe workers that must message each other. Set `Model` per "Per-phase routing table" below: `sonnet` only when every eligibility condition holds, otherwise `opus`, and `frontier` for security-surface work. Route to agent team only when the environment has agent teams enabled (how it is enabled: the pointer in "Composition risks" below); otherwise fall back to sub-agent workers or sequential

**Output:** PLAN.md's `## Execution shape` section, the one place the shape is written: the four-dimension table, the parallelism shape, the per-phase routing table, the scope-fencing tables and the sequential fallback. The user approves the shape at Step 5.

### Phase file-overlap matrix

| Phase | Files | Overlaps with |
|---|---|---|
| 1.1 | <files> | <other phases sharing files, or "none"> |
| 1.2 | <files> | <other phases sharing files, or "none"> |
| 1.N | <files> | <other phases sharing files, or "none"> |

### Dependency graph

- <Phase A → Phase B because B reads A's output / cites A's contract change>
- <Phase C activates a hook that affects Phase D's commit>
- <Phase E is independent of A, B, D>
- (or one-liner: "all phases sequential, semantic-source-first ordering")
- `phase_order` (plan Step 2) is a third axis beyond dependency order and parallelism: among phases no dependency forces, it sets the order (under the default `composed`: dead-code removal, then the integration slice, then the riskiest unknown, then scaffold, then the remaining features).

### Recommended shape

**Sequential** (when phases share files or have chain dependencies):

> Fully sequential: 1.1 → 1.2 → 1.3 → ..., <one-line rationale, e.g. "1.2 sweep state required clean before 1.3 detector activates">

**Parallel** (when ≥2 phases are file-disjoint and the independent work is material):

> Wave A (parallel sub-agents, single message): {phases}
> Wave B (sequential after Wave A returns): {phases}
> Cost note: N parallel agents multiply token usage vs sequential, so the user picks consciously

### Scope-fencing tables (required if parallel recommended)

Each agent gets an explicit ALLOWED whitelist + FORBIDDEN deny-list:

| Agent | Phase | ALLOWED files | LOC |
|---|---|---|---|
| A1 | 1.X | <whitelist> | <est> |
| A2 | 1.Y | <whitelist> | <est> |

**Each agent FORBIDDEN:** any file outside its ALLOWED list; PLAN.md (main session edits status only); other agents' territory; staging/commit/push operations (handled per the consuming project's own commit policy).

**Each agent reports at end:** work items completed + per-criterion Sanity Check verdict + actual LOC delta.

**Divergence escalation:** every worker brief carries the clause `/implementation:implement-dispatch` owns, its worker-brief item 2, quoted from there. This template keeps no copy.

### Sequential fallback (document inline)

Document a one-line fallback path if parallel orchestration fails:

> If a scope-fence violation or concurrent-edit race or an agent reports cannot-complete, abort that agent + fall back to sequential N → M → ... for the affected phase only. Other parallel agents continue.

### Per-phase routing table

Assign each phase an execution surface, a model and an attempts mark:

| Phase | Surface | Model | Attempts | Basis |
|---|---|---|---|---|
| <N> | <main-session / sub-agent worker> | <sonnet / opus / frontier> | <blank / multi-shape> | <one-line task-shape rationale> |
| 2 (example) | sub-agent worker | sonnet | | Closed file list, grep checks |

The `Attempts` column is blank for a phase with one plausible shape, which means one attempt. Write
`multi-shape` when Step 4.5 finds more than one plausible shape the design left open for the phase:
two or more ways to build it that each meet the design and the acceptance criteria, with nothing in
the design or the codebase to choose between them. A marked phase's body carries two more lines,
written before any dispatch:

- **Attempt constraints:** one stated constraint per attempt, each steering that attempt toward a
  different shape (for example "attempt 1: compute in one SQL query; attempt 2: compute in the
  service layer from cached rows").
- **Selection rule:** how a passing attempt is picked, as one of `first pass` (the first attempt
  whose verifier passes), `rank all` (every passing attempt ranked on named criteria) or `best-of`
  with its criteria (the passing attempt that scores best on them).

The mark records what the plan found and reads no setting; whether marked phases get several
attempts is decided at dispatch, by `/implementation:implement-dispatch`.

- **Main-session:** judgment-heavy, tightly coupled to conversation context, or requires user interaction
- **Sub-agent worker:** mechanical, file-disjoint volume work that returns a summary; every worker row implies a dispatch brief carrying the scope fence + the divergence-escalation clause (`/implementation:implement-dispatch` brief item 2)

The `Model` column decides which implementer agent a worker row dispatches to:

- **`sonnet`:** only when all of these hold: a closed scope fence, binary acceptance criteria, no open design decision, no cross-module contract change, and not security-surface work. A clear spec alone does not qualify a row: a migration or a performance optimization stays on `opus` or above however precise its spec. `/implementation:implement-dispatch` sends the row to `implementation:scoped-implementer`.
- **`opus`:** architectural work, per-file judgment, or multi-step reasoning, and the value to use when in doubt. A row with no `Model` value is treated the same way and goes to `implementation:implementer`.
- **`frontier`:** security-surface work (scope: `docs/contracts/loop-lane/README.md` §3 in this plugin's marketplace repository) and complex-stamped items, per the loop-lane convention's capability tiers, and major refactors and migrations and architecture planning.

This split is our routing rule. Two built-in levers sit beside it and are not part of it: the `opusplan` model setting, and model choice for agent teammates.

- **Pointer**: for the model split, see <https://platform.claude.com/docs/en/about-claude/models/choosing-a-model#model-selection-matrix> (correlate with <https://claude.dev/blog/which-claude-model-should-you-build-with#pick-a-model-by-task> and its TL;DR caveat on clear specs); for `opusplan`, see <https://code.claude.com/docs/en/model-config#opusplan-model-setting>; for teammates, see <https://code.claude.com/docs/en/costs#agent-team-token-costs>.

### Composition risks

- Parallel orchestration depends on sub-agent compliance with scope-fence discipline. The sequential fallback path must be documented in PLAN.md's `## Execution shape`
- PLAN.md edits stay main-session-only (status updates would race if agents edited PLAN); agents report back instead
- **Design for an agent team when the parallel-safe workers must message each other** (cross-layer feature, competing-hypothesis debugging) rather than just fan out and report back. That execution shape is an **agent team**, not independent fan-out sub-agents. The file-overlap matrix above is the team-safety check: decompose by **context boundary / disjoint clean-interface file-set, never by lifecycle role** (a planner/implementer/tester of one feature shares too much context). Dependency-order the task list so blocked tasks auto-unblock; disjoint file ownership is mandatory, not optional. Pointer: <https://code.claude.com/docs/en/agent-teams#avoid-file-conflicts>. For whether agent teams are available and how they are turned on, pointer: <https://code.claude.com/docs/en/agent-teams#enable-agent-teams>. Verify availability before routing a phase there, and keep the sub-agent fan-out or sequential path as the documented fallback
- The user's commit policy is unchanged. Staging/commits happen per the consuming project's own rules, never silently by parallel agents
