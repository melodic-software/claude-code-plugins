# Plan Template

## Contents

The execution shape of a multi-phase plan is in [execution-shape.md](execution-shape.md). Rules for stub, model-run, tracker-write, planned-breakage, inventory and large-scale phases are in [conditional-phases.md](conditional-phases.md).

- [Full Template](#full-template)
- [Abbreviated Template (for trivial/small tasks)](#abbreviated-template-for-trivialsmall-tasks)
- [Choosing the Right Scale](#choosing-the-right-scale)
- [Script Repeatable Operations (default deliverable)](#script-repeatable-operations-default-deliverable)
- [Sanity-Check Format (per-phase)](#sanity-check-format-per-phase)
- [Shape fences (per-phase)](#shape-fences-per-phase)
- [Sub-Topic Promotion Trigger](#sub-topic-promotion-trigger)
- [Decision ids (tagged decisions)](#decision-ids-tagged-decisions)
- [Criterion ids (traced to phases)](#criterion-ids-traced-to-phases)
- [Phase Review tags (optional per phase)](#phase-review-tags-optional-per-phase)
- [Visual parity (optional per phase)](#visual-parity-optional-per-phase)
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
- <Verification that spends model runs (evals, agent fan-outs, benchmark batches): follow conditional-phases.md "Model-run phases">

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

## Domain-specialist skills during planning

When the plan touches a domain (cloud deployment, AI/ML library selection, edge compute, MCP server design, project scaffolding) that has a dedicated skill among the available skills, cite that skill's slash invocation for deeper analysis during planning and stress-testing rather than reasoning from general knowledge. Enumerate the skills actually available (enabled, not merely installed); do not assume a roster.
