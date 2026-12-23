# Conditional phase rules

Each section applies only to a plan that meets the condition create.md names for it. Read the one that applies.

## Stub phase

Add one phase that commits the stub files: right after `phase_order`'s dead-code removal step, or first when the plan has none (`riskiest-first`, or a bug fix under `composed`). Take the files and signatures from the design's `## Stub scaffold` section when `/planning:design` wrote one; otherwise derive them from the interfaces the plan introduces. Each stub body is the language's ordinary not-implemented form. When the stubs leave the build, the tests or the lint red (an existing test now reaches a stub that throws, a linter flags the unused parameters), the stub phase carries a `**Planned breakage:**` line naming the stub paths and the later phase that makes them pass ("Planned breakage" below).

## Baseline capture

Capture the baseline before the change: invoke `/verification:measure performance baseline` (if enabled) (perf) or `/verification:measure metrics baseline` (if enabled) (code metrics) via the Skill tool, or measure the pre-change state manually; this skill routes, never reimplements. Store the raw capture under `<memory_dir>/<topic-slug>/baselines/` (default `.work/`; machine-bound, never committed), then record the distilled baseline value + target in PLAN.md. After the change, re-measure and compare through the same route (its `compare` phase reads the stored baseline, or re-measure manually) and record the comparison in PLAN.md as distilled values only. PLAN never cites the memory-slice capture path, which would dangle outside the writing checkout. Never claim an improvement without a baseline.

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
