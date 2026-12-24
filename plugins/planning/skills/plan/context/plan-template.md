# Plan Template

## Contents

- [Full Template](#full-template)
- [Abbreviated Template (for trivial/small tasks)](#abbreviated-template-for-trivialsmall-tasks)
- [Choosing the Right Scale](#choosing-the-right-scale)
- [Script Repeatable Operations (default deliverable)](#script-repeatable-operations-default-deliverable)
- [Sanity-Check Format (per-phase)](#sanity-check-format-per-phase)
- [Shape fences (per-phase)](#shape-fences-per-phase)
- [Sub-Topic Promotion Trigger](#sub-topic-promotion-trigger)
- [Execution-shape analysis](#execution-shape-analysis)
- [Large-scale changes (migrations, library swaps, broad refactoring)](#large-scale-changes-migrations-library-swaps-broad-refactoring)
- [Decision ids (tagged decisions)](#decision-ids-tagged-decisions)
- [Criterion ids (traced to phases)](#criterion-ids-traced-to-phases)
- [Phase Review tags (optional per phase)](#phase-review-tags-optional-per-phase)
- [Planned breakage (optional per phase)](#planned-breakage-optional-per-phase)
- [Visual parity (optional per phase)](#visual-parity-optional-per-phase)
- [Model-run phases](#model-run-phases)
- [Phase-entry checks for tracker writes](#phase-entry-checks-for-tracker-writes)
- [Checkbox inventory pattern](#checkbox-inventory-pattern)
- [Domain-specialist skills during planning](#domain-specialist-skills-during-planning)

Scale to the task. Not every section is needed for every plan. A trivial fix needs 3-5 bullets. A cross-cutting change needs the full template.

## Full Template

These sections sit under PLAN.md's `## Plan`, before the first phase ([plan-md-anatomy.md](../templates/plan-md-anatomy.md)). The `## Brief` above them is the spec: its Problem, Goal, Acceptance criteria and Out-of-scope are what the plan builds to, so `## Plan` restates none of them and writes no Goal of its own.

```markdown
Citations checked at: <the full commit SHA check-plan-citations.sh printed at Step 4.7>

### Behavior

- B1: <one observable claim, one sentence> (AC1)
- B2: <...> (AC2, AC3)

Process criteria: <criterion ids no behavior shows; omit when none>

### Load-bearing assumptions

| Assumption | Source | Falsifying check | Response if false |
|------------|--------|------------------|-------------------|
| <one Brief Captured assumption, or one the plan adds> | <`Brief`, `PRD`, `plan`, or the research file> | <the phase Sanity Check that shows it false, e.g. "Phase 2 Sanity Check: `grep -c ...` prints 0"> | <Minor: proceed and note / Moderate: flag and continue, never adopt a better option unasked / Major: stop and replan> |

### Prototype evidence

<one row per prototype this plan consumes, filled from that prototype's durable note. Omit the section when the plan consumes no prototype>

| Prototype | Evidence | Left unproven |
|-----------|----------|---------------|
| <the question the prototype settled> | <branch `<name>` at commit `<SHA>`, or the local path followed by `not pushed: <reason>`> | <each point the prototype did not show, separated by `; `, or `none recorded` when its note names none> |

### Standards grounding

<which consumer standards shaped this plan, from the grounding step. Skipped at trivial scale only: state "Skipped: trivial scale, ambient context only". Each review-criteria file whose index row matches the plan's paths gets its own row, surface `review-criteria`, its path in "Sections cited">

| Surface | Sections cited | Layer provenance |
|---------|----------------|------------------|
| <surface id from the index> | <file + section(s) loaded> | <team / personal override / user-global> |

### Approach

Appetite fit: <one line on how the approach fits the Brief's appetite; omit when there is no Brief or the appetite is `not assessed`>

#### Steps

1. <Step with rationale>
2. <Step with rationale>
3. ...

#### Files Affected

| File | Action | What changes |
|------|--------|-------------|
| `path/to/file.cs` | Modify | Add caching decorator |
| `path/to/new-file.cs` | Create | New cache configuration |
| `path/to/old-file.cs` | Delete | Replaced by new approach |

#### File Inventory (when plan touches ≥ `plan_inventory_min_files` files, default 10)

When a plan or phase touches `plan_inventory_min_files` or more files (default 10), emit a checkbox inventory table. Checkboxes enforce verification discipline: the agent ticks each file as processed; the reviewer sees completeness at a glance.

| File | Action | Rationale |
|------|--------|-----------|
| [ ] `path/to/file.cs` | MODIFY | Add caching decorator |
| [ ] `path/to/new-file.cs` | CREATE | New cache configuration |
| [ ] `path/to/old-file.cs` | DELETE | Replaced by new approach |
| [ ] `path/to/keep-file.cs` | KEEP | Audited, no changes needed |

**Action vocabulary:** KEEP (audited, no change), MODIFY (edit content or frontmatter), CREATE (new file), DELETE (remove), MOVE (rename/relocate), MERGE (combine into another file).

**Location:** per-phase in the plan body, not a separate top-level section. Each phase lists only the files it touches. Files appearing in multiple phases get a row in each.

**When to use KEEP:** include files audited and deliberately left unchanged. It documents completeness ("we looked at this and it's fine") vs omission ("we forgot about this").

**Below threshold (fewer than `plan_inventory_min_files` files):** the "Files Affected" table above is sufficient, with no checkboxes needed.

#### Dependencies

| Package | Version | Source URL | As of |
|---------|---------|------------|-------|
| <library, tool, service, or in-repo path this plan relies on> | <version the plan builds against; `n/a` for in-repo code> | <docs or release page read; `n/a` for in-repo code> | <date the source was read> |

- <What depends on this plan: downstream consumers, tests, CI>

#### Pre-flight consumer check (when migrating a contract)

When a phase migrates a contract surface (frontmatter schema, JSON schema, public API, env-var shape, file format, exported function signature), list "Identify consumers" as the first work item:

1. **Pre-flight (first item):** `Grep` + `Glob` for scripts/hooks/workflows/sibling components parsing the contract surface. Document parse paths.
2. Migration work items follow.
3. Consumer-update work items (if pre-flight surfaces affected consumers).

Without pre-flight, migrations break consumers silently. Example: a frontmatter field migration must pre-flight scripts parsing the field via `yq` / `grep` / a YAML library.

### Alternatives Considered

| Alternative | Why rejected | Switch condition |
|-------------|-------------|------------------|
| <Approach A> | <Specific reason, not just "too complex"> | <the observable fact that would make A the better choice> |
| <Approach B> | <Specific reason> | <...> |

### Test Strategy

> **Invoke `/tdd:principles` via the Skill tool (if enabled) when writing this section.** It provides authoritative guidance on what to test, testing styles (output/state/communication), when to mock, and testable architecture patterns. Which test type each changed file needs (unit / integration / e2e / architecture / analyzer) is classified by `/testing:plan`'s test-type table when the `testing` plugin is enabled; cite it rather than restating, and otherwise apply standard test-design judgment. Test-first (Red-Green-Refactor) is the default; specify test-after only when genuinely impractical.

- <How to verify the changes work: specific test types, not just "write tests">
- <Test boundaries: the public interfaces the tests drive, each marked existing or newly introduced (rules: context/create.md Step 2, "Test strategy")>
- <TDD approach: which tests get written first, what assertions prove the behavior>
- <Bug fixes: name the regression test that fails pre-fix, or document an explicit carve-out with rationale>
- <Edge cases to cover>
- <Existing tests that need updating>
- <Verification that spends model runs (evals, agent fan-outs, benchmark batches): follow "Model-run phases">

### Risks and Mitigations

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|------------|
| <What could go wrong> | Low/Med/High | Low/Med/High | <How to prevent or handle it> |
```

## Abbreviated Template (for trivial/small tasks)

The Brief above it still carries the Goal with its Finish line, and its Acceptance criteria, or the `No Brief` line's `Goal:` line does (context/create.md Step 1); the abbreviated plan restates neither.

```markdown
## Plan: <title>

### Behavior

- B1: <one observable claim, one sentence> (AC1)

**Appetite fit**: <one line; omit when there is no Brief or the appetite is `not assessed`>

**Steps**:
1. <step>
2. <step>
3. <step>

**Test**: <how to verify>
```

## Choosing the Right Scale

The plan depth should match the blast radius. The file counts are the `plan_size_bands` defaults; a repository's resolved values replace them ([`../../../reference/config.md`](../../../reference/config.md) "Convention-home keys"):

- **Trivial** (typo fix, doc update, single-line config): abbreviated template, 3-5 bullets
- **Small** (new rule, simple feature, 2-5 files): abbreviated template with test strategy
- **Medium** (new library, module changes, 5-15 files): full template, alternatives and risks included
- **Large** (architecture change, cross-cutting refactor, new service): full template + stress-test

Standards grounding follows the same scale: trivial plans skip the "Standards grounding" element (ambient context only, with no standards fetch); small plans ground the matched surfaces with a brief citation line (the standards a change is built to are the ones it is reviewed against, whatever its size); medium and large plans carry the full element for the surfaces they touch.

Calibration examples by scale:

- **Trivial:** fix a typo in a convention doc; bump an SDK version pin
- **Small:** add a new lint rule; introduce a single utility in an existing shared library
- **Medium:** a new shared library; add a cache to a query handler; a new module in a modular monolith
- **Large:** module extraction; auth-provider integration; a cross-cutting refactor touching multiple apps and libraries

When in doubt, err toward more detail. A plan that's "too detailed" wastes 30 seconds reading. A plan that's "too brief" wastes 30 minutes fixing assumptions.

## Script Repeatable Operations (default deliverable)

When any phase includes ≥3 sequential shell commands that could conceivably re-run (migrations, verifications, setup flows, audit sweeps, cleanup routines), the phase deliverable is a script (in the project's tooling directory, per its conventions), not copy-paste commands in PLAN.md.

**Plan body shows:** script flow (pseudocode), expected inputs/outputs, `--dry-run` behavior, rollback path. Not the raw commands a user would type manually.

**Script conventions:** `--help` (usage), `--dry-run` (preview), idempotent re-run, a co-located test where the project's conventions call for one, lint-clean.

**Exceptions (manual steps acceptable):**

- Truly one-time + platform-interactive (GUI auth flows, hardware provisioning)
- ≤2 commands with no conditional logic (inline in PLAN.md is simpler)
- Commands that require human judgment at each step (no deterministic path)

**Anti-patterns:**

- A 10-step copy-paste sequence in a PLAN.md phase body (should be a script)
- "Run these commands in order" without error handling or prereq checks
- Migration docs that become stale after first use

## Sanity-Check Format (per-phase)

Every phase ends with at least one `**Sanity Check:**` bullet. Criteria must be mechanically verifiable: a specific grep, file Read assertion, build exit code, test exit code, or runtime probe a fresh cleared session can execute without inferential judgment.

**Verifiable format** (acceptable):

- `**Sanity Check:**` `grep -c "<pattern>" <file>` returns 0
- `**Sanity Check:**` build exit 0; tests exit 0 across <test projects>
- `**Sanity Check:**` `<file>` line N matches `<regex>`; `<file>` does not contain `<deprecated-pattern>`
- `**Sanity Check:**` the project's pre-commit hooks pass against a staged sample fixture

**Vague format (rejected, rewrite as verifiable):**

- ~~"Documentation looks appropriate"~~
- ~~"Code behaves as expected"~~
- ~~"All cases covered"~~
- ~~"Convention applied correctly"~~

When in doubt, surface the exact command a reviewer would run.

## Shape fences (per-phase)

A phase shows which code changes in a `shape` fence, anchored to the code it touches:

````markdown
```shape <path>[#<symbol>][ L<n>]
<one shape>
```
````

- **Forms.** The body is one of `/visualization:visualize`'s code-shape sketches: a call tree, a shallow file tree, or a diff-shaped delta over one of them.
- **Anchor.** `<path>` is from the repository root. A file path takes `#<symbol>`, a token with no spaces that occurs as a whole word in the file; a directory path needs none, and a symbol it carries is searched for in that directory. `L<n>` is optional and names the line the symbol is on.
- **Level.** The shape says where the change goes and what calls what. Types, signatures and contracts belong to `## Design`; a phase cites the Design subsection rather than restating them.
- **Checked.** The Step 4.7 citation gate fails an anchor whose path is missing (`shape-missing-path`), whose symbol is absent (`shape-missing-symbol`), whose `L<n>` is past the file's end (`shape-past-end`), that puts `L<n>` on a directory or names a submodule (`shape-not-a-file`), or that does not parse (`shape-malformed`). It warns (`shape-line`) when line `<n>` lacks the symbol. Only an outermost fence is checked, so quote a shape example inside a longer fence.

## Sub-Topic Promotion Trigger

Recommend promoting a phase to its own topic directory (with its own PLAN.md) when it exhibits any:

- >5 distinct work items
- >300 LOC delta estimate
- Own exploration or research need (the phase has its own external research questions)
- 2+ sub-phases of its own (the phase has internal structure that wants its own PLAN section)
- Independent commit boundary (the phase produces a separately-mergeable PR-shaped chunk)

Sub-topics keep the parent PLAN.md scannable and give the promoted work its own clean-context boundary. A sub-topic PLAN.md inherits the parent PLAN structure (Brief, Plan sections recursively).

## Execution-shape analysis

Step 4.5 loads this section. For plans with ≥2 phases. Single-phase plans and trivial fixes skip this section entirely; skipped = all-main-session execution, stated in one line. The hub states the agent-team routing rule and the early-escalation rule; this is the analysis.

**Analysis steps:**

1. **File-overlap matrix**. For each phase pair (i, j), check whether their ALLOWED file lists intersect. Zero overlap = parallel-safe candidate. Split shared state before serializing: when two phases would write the same file, table or config key, hand each its own file, key range or module, and make them wait on each other only for a rule that has to hold across both writes
2. **Dependency graph**. Explicit (Phase A produces output Phase B consumes; Phase A's contract change is cited by Phase B's Sanity Check) + implicit (semantic-source-before-mechanical-execution; sweep-before-detector-activation)
3. **Identify Wave A (parallel-safe set)**. Largest subset with zero file overlap and no inter-phase dependencies
4. **Identify Wave B+ (sequential)**. Phases blocked by Wave A outputs
5. **Recommend shape**. Recommend parallel when ≥2 phases are parallel-safe and the saving is material (roughly ≥100 LOC of independent work). Otherwise document sequential as the default. Sequential remains a valid choice even with opportunity present
6. **Author scope-fencing tables**. For each parallel agent: ALLOWED files (whitelist) + explicit FORBIDDEN (PLAN.md, other agents' territory) per "Scope-fencing tables" below
7. **Surface the cost**. Parallel agents multiply token usage; state "N agents parallel vs sequential" so the user picks consciously
8. **Document sequential fallback**. An explicit path back to sequential ordering if parallel orchestration fails (scope-fence violation, concurrent-edit race, an agent reports it cannot complete)
9. **Assign per-phase execution surface and model**. Give each phase a routing row (`Phase | Surface | Model | Attempts | Basis`), with `Attempts` blank (one attempt) or `multi-shape` per "Per-phase routing table" below: main-session for judgment-heavy or tightly-coupled work, sub-agent worker for mechanical or file-disjoint volume work, agent team for parallel-safe workers that must message each other. Set `Model` per "Per-phase routing table" below: `sonnet` only when every eligibility condition holds, otherwise `opus`, and `frontier` for security-surface work. Route to agent team only when the environment has agent teams enabled (how it is enabled: the pointer in "Composition risks" below); otherwise fall back to sub-agent workers or sequential

**Output:** PLAN.md's `## Execution shape` section, the one place the shape is written: the parallelism shape, the per-phase routing table, the scope-fencing tables and the sequential fallback. The user approves the shape at Step 5.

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

## Large-scale changes (migrations, library swaps, broad refactoring)

When the plan involves changes across many files (10+), library migrations, or API replacements, include these additional planning dimensions:

### Discovery scan

Before planning the approach, inventory the full scope:

- Grep for all usages of the old pattern/library/API across the codebase
- Count affected files and classify by ecosystem
- Identify documentation that references the old pattern (plan a post-migration doc sweep to catch stragglers)

### Execution strategy

| Scenario | Strategy |
|----------|----------|
| Uniform, repetitive changes (same transform across many files) | Parallel sub-agent workers with scope fences |
| Complex changes requiring judgment per file | Sequential implementation with per-file commits |
| Mixed, some uniform and some complex | Hybrid: parallel for the uniform part, sequential for the rest |

### Post-implementation quality passes

The plan should capture migration-specific inputs the downstream quality passes will need:

- Whether documentation needs a sweep (did the migration rename APIs, libraries, or patterns?)
- What grep pattern to use for the **completeness check** (remnants of the old pattern are bugs, not TODOs)

### Tidy First discipline

Per Kent Beck: separate structural commits (renames, extracts, reorganizations) from behavioral commits (new features, API changes). This applies especially to large migrations: the structural scaffolding commit should be reviewable and revertable independently from the behavioral changes.

## Decision ids (tagged decisions)

A decision the plan tags `[EXEC-SHAPE]` or `[FALLBACK]` carries an id that its row in the "Decisions made (gate-passed)" table repeats, so the outcome gate maps every tag to its row:

```markdown
- Add `.chezmoiignore`. [EXEC-SHAPE D1]
- Retry once on a lock timeout. [FALLBACK D2]

| Decision | What it changes in the plan | Basis (evidence) | Source |
|---|---|---|---|
| D1 Ignore file first | Phase 1 adds `.chezmoiignore` | chezmoi docs read this session | plan |
| D2 One retry on lock timeout | Phase 2 retries the apply once | existing retry helper read this session | plan |
```

The id sits at the start of the row's first column; the table keeps its `Decision | What it changes` header. Several tags may cite one id. A bare tag with no id still passes the gate, with a warning. Rules: [tag-decisions.md](tag-decisions.md) "Presentation contract".

## Criterion ids (traced to phases)

Every acceptance criterion carries an id, and every phase names the ids it satisfies, so the outcome gate's `criteria` criterion reports a criterion no phase covers. The behavior list maps each criterion to a behavior, and each behavior to the phases that deliver it:

```markdown
### Acceptance criteria
- AC1: `chezmoi apply --dry-run` exits 0 on a fresh machine
- AC2: the PR body links the issue it closes

## Plan

### Behavior
- B1: A fresh machine gets the shell config from one `chezmoi apply`. (AC1)
Process criteria: AC2

### Phase 1: Integration slice [TODO]
**Satisfies:** AC1, AC2
**Delivers:** B1
```

- The Brief's criteria keep the ids `/planning:interview` gave them. A Brief whose criteria have none gets `AC1`, `AC2`, ... prefixed in order, with no criterion's text changed.
- A criterion the plan adds (a minimal Brief, or one the Brief lacked) goes under an `### Acceptance criteria` heading in `## Plan` with the next unused id; an id is never reused.
- The `**Satisfies:**` line sits in the phase section, under its heading, and lists ids only. Several phases may satisfy one id. A phase that serves something a criterion needs (a test, a migration, a dead-code removal) without satisfying one carries no line.
- The gate fails a criterion id no phase satisfies, a satisfied id no criterion defines, a criterion without an id beside ones with ids, and an id used twice. A plan whose criteria carry no id passes with a warning.
- `### Behavior` is the first `###` under `## Plan`, after the `Citations checked at:` line and before a plan-added `### Acceptance criteria` block. Each item is `- B<n>: <claim> (AC<i>, ...)`: one sentence naming what a user or caller sees, split by behavior, never by file, layer or order of work. B ids are unique, and each item cites at least one defined criterion id.
- Every criterion id is cited by a behavior or listed on the `Process criteria:` line, never both. The Process line holds criteria no behavior shows, such as a PR-body rule; a phase still names each one on its `**Satisfies:**` line.
- A phase that builds a behavior carries a `**Delivers:**` line under its heading listing B ids only. Every B id is delivered by at least one phase, and a Delivers id names a defined behavior.
- The gate's `behaviors` criterion fails a plan that breaks any of these rules or has no list. A plan with no criterion id passes it with a warning.

## Phase Review tags (optional per phase)

When a phase touches a review concern that should be caught at the phase boundary (not deferred to PR), add a `Review:` line immediately under the phase header. For the four concern tags below, implementation dispatches a fresh-context sub-agent review before the phase commit; that phase-boundary review applies to these tags only.

```markdown
### Phase N: <name> [TODO]
Review: architecture   # structural integrity, dependency direction
Review: security       # auth, input handling, secrets
Review: concurrency    # races, shared state
Review: code-design    # repeated facts, cascades, configurability, testability, observability
```

Each tag maps to a `/review:quality-gate` mode: `architecture`, `security` and `code-design` to the mode of the same name, `concurrency` to `/review:quality-gate slice concurrency`. The review rates at the Brief's `Quality bar:` line, which implementation reads from the plan and passes with the phase diff; a phase never repeats it.

Tag `Review: code-design` on any phase that adds or changes a contract, type, module, or a fact or rule several files read, skill and instruction Markdown included; omit it only for trivial edits. A phase that changes only Markdown or a shared value still takes the tag, because the copies it spreads are what that review catches.

A phase that changes what users see or do can also carry one optional evidence value, written as a plain description of the evidence:

```markdown
Review: screenshots of each changed screen, plus a short recording of the changed interaction
```

Leave out the recording when no interaction changes. No reviewer runs on this value at the phase boundary: the evidence is gathered when the pull request is marked ready (`/source-control:pull-request ready`, when it is among the available skills; otherwise attach it by hand) and linked from the pull request. A phase that must leave its screens unchanged uses [Visual parity](#visual-parity-optional-per-phase) instead.

## Planned breakage (optional per phase)

When a phase knowingly leaves the build, the tests or the lint red until a later phase lands (stub signatures before their callers, a schema change before its readers), declare it in that phase so implementation tells the planned failure from a regression:

```markdown
### Phase N: <name> [TODO]
**Planned breakage:** <build | tests | lint> red until Phase <M> for <failing paths or test filter>: <reason>
```

- `<M>` is a later `### Phase` heading; order is the heading order, so `2.5`, `3a` and `IV` all work. The span runs from this phase to the end of Phase `<M>`, where the named failures must be green.
- The `for` clause names exactly what may fail: paths (`src/billing/`) or a test filter (`-k invoice_totals`). Implementation treats any failure outside it as a real failure.
- One line per kind. The last phase cannot declare one: nothing after it closes the span.
- Step 4.7's `planned-breakage` criterion fails a line with another kind, no `until Phase`, no `for` clause, or a target phase that is missing or not later.

Omit the line when every phase ends green.

## Visual parity (optional per phase)

When a phase must leave the UI looking exactly as it did (a refactor, a component-library swap, a
styling migration), list the screens and states it holds:

```markdown
### Phase N: <name> [TODO]
**Parity contract:** <screen (state)>, <screen (state)>, ...
```

Implementation's refactor mode captures those states before the phase's first edit and compares
them at each green checkpoint through `/testing:check-visual-parity`, when it is among the
available skills. Name states a capture can reach, such as `order list (empty)` or
`checkout (card declined)`. Omit the line when the phase may change how the UI looks.

## Model-run phases

A phase or test step that spends model runs (evals, agent fan-outs, benchmark batches) is ordered
and capped before approval, so one bad assumption cannot burn a whole batch:

1. **Reproduce first.** The first work item is the cheapest check that the problem being fixed
   reproduces. Its result is graded and read before any baseline or comparison batch starts; a
   problem that does not reproduce stops the phase.
2. **Measure, then size.** Run 1-2 runs, record the tokens each used, and derive the run count
   from that measurement, never from an estimate.
3. **Budget the runner.** The phase carries a run count the runner enforces:

```markdown
### Phase N: <name> [TODO]
**Run budget:** <N> runs, sized from <tokens per run> measured on <1-2> runs; the runner refuses run <N+1> and launches nothing after the first usage-limit error
```

Raising the budget is a plan change that goes back to the user.

## Phase-entry checks for tracker writes

When any phase ends in creating a work item (e.g. `/work-items:track add`), the plan body must structure that phase so the create call cannot dispatch without first verifying no duplicate exists. The pivot path (comment on the existing item) must be listed explicitly, not deferred to runtime judgment. Each step names a `/work-items:track` action, invoked via the Skill tool; without the `work-items` plugin, write the same three steps with the tracker's own tooling.

Required phase shape:

````markdown
### Phase N: <name>

- [ ] **Phase-entry check** (first work item, verifies no duplicate exists, open and closed):
  `/work-items:track search "<key-term>"`
- [ ] **If search returns a match** → pivot: `/work-items:track edit <id> --comment-file <path>` instead of creating a duplicate. Skip the remaining create steps; close the phase with the comment URL as evidence
- [ ] **If search returns empty** → proceed with create:
  `/work-items:track add --label '<label>' --body-file <path> "<title>"`
- [ ] **Sanity Check:** the item ID (newly created or pivoted-to) recorded in the phase notes; URL captured
````

Opening a PR (`/source-control:pull-request create`) does not need an equivalent phase-entry check, because the forge refuses a second open PR from a branch that already has one, so duplicates are structurally prevented.

## Checkbox inventory pattern

When a plan involves moving, renaming, or modifying a group of files (batch migrations, directory reorganizations, rename sweeps), emit per-file checkbox inventories per phase:

```markdown
### Phase N: <slice name>

**File moves:**
- [ ] `git mv old/path/file.sh new/path/`
- [ ] `git mv old/path/file.test.sh new/path/`

**Reference updates:**
- [ ] `consumer-a.sh`: source path updated
- [ ] `consumer-b.md`: documentation ref
- [ ] `.github/workflows/ci.yml`: CI path trigger

**Sanity Check:**
- [ ] `grep -rn 'old/path/file' --include='*.sh' --include='*.md' .` returns empty
- [ ] the project's test suite passes
```

**When to use:** the plan involves ≥3 files being moved/renamed and each file has downstream references requiring update. Checkbox granularity = one box per file move + one box per reference-update site + one box per sanity-check criterion.

**Why:** mechanical refactors across many files have high "forgot one reference" risk. Per-file checkboxes make progress trackable across cleared-context boundaries and make sanity-check grep patterns explicit. Implementation ticks boxes as work completes.

## Domain-specialist skills during planning

When the plan touches a domain (cloud deployment, AI/ML library selection, edge compute, MCP server design, project scaffolding) that has a dedicated skill among the available skills, cite that skill's slash invocation for deeper analysis during planning and stress-testing rather than reasoning from general knowledge. Enumerate the skills actually available (enabled, not merely installed); do not assume a roster.
