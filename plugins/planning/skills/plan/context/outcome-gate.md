# Step 4.7: Outcome gate

Read from SKILL.md "Step 4.7: Outcome gate (before Step 5. Verify the PLAN, not a recap)". `<plugin-root>` below is the plugin root SKILL.md names in "Steps 1 to 4.6: the create route": substitute it before running a command.

Before presenting at Step 5, persist the composed plan as a **draft** to `<memory_dir>/<topic-slug>/PLAN.md` (default `.work/`; the final-persist step updates the same file after approval and applies `plan_store`; the draft is never published), then check the artifact against binary criteria read off it, not a holistic "is the plan good?" recap. Any FAIL → fix the PLAN before presenting.

## Mechanical criteria (`check-plan-outcome.sh`)

Run `bash "<plugin-root>/scripts/check-plan-outcome.sh" <PLAN.md>` and require exit 0. It prints one `criterion=<name> status=<pass|fail>` line per mechanical criterion:

- **Every phase has ≥1 `Sanity Check`**, counted per phase section.
- **Every phase carries a valid status tag**. Each `### Phase N:` ends in `[TODO]`, `[DOING]`, or `[DONE]`.
- **Every unilateral decision has a table row**. When the plan carries an `[EXEC-SHAPE]` / `[FALLBACK]` tag from Step 4.6, the "Decisions made (gate-passed)" table (`| Decision | What it changes in the plan | ...`) is in PLAN.md with at least one row. A tag may carry an id (`[EXEC-SHAPE D4]`) that its row starts its first column with; the script fails a tag id with no row and a row id no tag cites, and prints `mapped=<n>` (see [context/tag-decisions.md](tag-decisions.md) "Presentation contract").
- **Blast radius assessed**. A Blast-radius line naming LOW, MEDIUM, HIGH, or CRITICAL exists (from Step 3b).
- **Planned breakage is well formed**. Each `**Planned breakage:**` line (the optional per-phase line in [context/conditional-phases.md](conditional-phases.md)) sits in a phase section, names a kind of `build`, `tests` or `lint`, a later `### Phase` heading to stay red until, and the failing paths or test filter: the `planned-breakage` criterion. A plan with no such line passes.
- **Every acceptance criterion maps to a phase**. Each criterion opens with its id (`AC1:`) and each phase names the ids it satisfies on a `**Satisfies:**` line; the `criteria` criterion names each id no phase satisfies (`unmapped=`), per [context/plan-template.md](plan-template.md) "Criterion ids". A `warning=criteria-without-ids` line means the criteria still need ids: add them, then rerun.
- **The plan opens with its behavior list**. `### Behavior` is the first `###` under `## Plan`; every criterion id is cited by a behavior or listed on its `Process criteria:` line, never both, and every behavior is delivered by a phase's `**Delivers:**` line: the `behaviors` criterion, which names each failure (`list=missing`, `list=not-first`, `uncited=`, `undelivered=`, ...) per [context/plan-template.md](plan-template.md) "Criterion ids". A plan with no criterion id passes it with a `warning=behaviors-without-criterion-ids` line.
- **Paths are portable**. No drive-letter path and no `/Users/<name>` or `/home/<name>` path, since a published PLAN.md is read on other machines; a deliberate example carries `<!-- path-example -->` on its line.

## Citation check (`check-plan-citations.sh`)

Then run `bash "<plugin-root>/scripts/check-plan-citations.sh" --commit HEAD <PLAN.md>` from the repository the plan cites and require exit 0: every `path:line` citation (a path from the repository root, then a line, a `start-end` range, or a comma list of them) names a file and lines that exist at that commit, and each one that does not prints a `citation=` line with its reason. Each outermost `shape` fence's anchor is checked at the same commit; a failing or warned anchor prints a `shape=` line with its reason, and only the `shape-line` warning passes (reasons: [context/plan-template.md](plan-template.md) "Shape fences"). Cite lines as they stand at that commit, and cite a file outside it (a memory-slice file) without a line number. Write the `commit=` value it prints into PLAN.md's `Citations checked at:` line, so a reader knows which tree the line numbers describe. A deliberate example, or a host and port the script reads as a citation, carries `<!-- citation-example -->` on its line.

## Checked by reading, or by their own script

- **Every phase traces to a criterion**. Walk the phases against the Brief's Out-of-scope section: no phase does work it lists, and every phase and work item serves a criterion or something a criterion needs (a test, a migration, a dead-code removal the `phase_order` step calls for). Cut anything else, or surface it as an Open Decision for the user to keep: work beyond the criteria otherwise surfaces only in review.
- **Each tag has its own row**. Every tagged decision appears in that table with its what-it-changes column filled; below-bar decisions were interviewed, not decided. The script maps only tags that carry an id; a bare tag passes with a `warning=bare-tag` line, so map those by reading.
- **Displaced answers are listed at Step 5**. When an interview ledger exists, run `bash "<plugin-root>/scripts/check-open-questions.sh" --ledger <ledger>`. It passes when the verdict reports `open=0` and `superseded=N` (exit 1 is expected when N > 0) and every id on the ledger's `| superseded-by-plan |` rows (the verdict prints only the count) appears in the Step 5 "Displaced answers and new external effects" block.

This self-check does not replace the human approval at Step 5; the user is the terminal gate. The unattended-run rule stays in SKILL.md "Step 4.7: Outcome gate (before Step 5. Verify the PLAN, not a recap)".
