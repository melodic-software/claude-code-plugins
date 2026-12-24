# Step 5: Present for Approval

Read from SKILL.md "Step 5: Present for Approval". `<plugin-root>`, `medium`, and `use_ask_user_question` below are the values SKILL.md resolves there: substitute `<plugin-root>` before running a command; an unexpanded or empty value means unset (for `use_ask_user_question`, off; for `medium`, pass `""`).

The plan is a proposal, not a commitment. The user approves, modifies, or rejects it before execution begins. Unattended approval follows the Gates rule in SKILL.md "Step 4.7: Outcome gate (before Step 5. Verify the PLAN, not a recap)".

## Include in the presentation

1. The structured plan (Step 2, updated by Steps 3-4 if applicable)
2. Blast-radius assessment (Step 3b)
3. Reviewer line (Step 3): `Reviewer: ran (<reason>)` or `Reviewer: skipped (<reason>)`, e.g. `Reviewer: skipped (blast radius LOW, no trigger)`; then the stress-test summary (Step 4, if run), or "Skipped: blast radius LOW or MEDIUM; Step 4 needs HIGH or CRITICAL or a user request", or "Skipped: `plan_stress_test` is `reviewer`"
4. **Execution shape** (Step 4.5): the parallelism shape and per-phase routing table, with each `multi-shape` phase's attempt constraints and selection rule. Skipped for single-phase plans
5. **Displaced answers and new external effects** ([context/create.md](create.md) "Plan changes after the Brief"). One bullet per changed answer, `Q<N> (<plain name>): you answered <was>; the plan proposes <new>`, then the new external effect and the source (`reviewer fix`, `research update`, or `stress-test finding`); a change with no answer behind it leads with `none` in place of `Q<N>`. Omit the block when empty. The approval request says one "approve" reconfirms every listed row, and a reply naming a row handles that row alone
6. **Decisions made (gate-passed)** (Step 4.6). Table per [context/tag-decisions.md](tag-decisions.md) "Presentation contract": `Decision | What it changes in the plan | Basis (evidence) | Source`, one row per gate-passed `[EXEC-SHAPE]` / `[FALLBACK]` tag and per deferred Brief question the plan resolved (Source `deferred Q<N>`), written for a cold reader (no session shorthand). Below-bar decisions never appear here. An empty section ("no unilateral decisions. Every PLAN item traces to brief") is valid
7. **Explicit approval request**: "Approve this plan to proceed to execution, or provide feedback to revise. Anything tagged `[EXEC-SHAPE]` or `[FALLBACK]` above is /planning:plan's discretion. Flag any you want changed." When item 5 lists rows, add: "One 'approve' also reconfirms every changed answer listed above; name a row to restore it instead." Then name each Brief deferred question still open with **arbiter: USER-RESERVED**, with the plan's proposal, as needing its own reply
8. **Highest-leverage replies**: close with 2-4 pre-drafted one-line revision replies, one per flagged close call or gate-passed decision, each a copyable sentence that flips exactly that decision (e.g. "Switch phase 2 to the queue-based alternative"). The user's cheapest possible reaction is pasting one back; a presentation whose flagged decisions have no pre-drafted flip line makes the user compose the revision themselves

## Presentation order and interactive plan view

**Presentation order: tweak-likelihood first.** Lead with what the user is most likely to change: data-model/schema choices, type interfaces and public APIs, and user-facing surfaces (flag close calls with their alternatives); mechanical, low-judgment work goes last. Phase execution order stays as `phase_order` set it in Step 2. After the presentation, offer an interactive plan view built from the draft PLAN.md (its Brief, behaviors, acceptance criteria, decisions and phases, each linked from the page, and a reply that names the phases to change, sent to this session through `session-bridge` when connected). `PLAN.md` stays the record, and the view writes nothing back to it. Build it only with `<plugin-root>/scripts/build-view.mjs plan --record <PLAN.md>`, never hand-written; it runs the shared medium resolver and publish gate with this plugin's `medium` option (resolved in SKILL.md "Step 5: Present for Approval", or `""` when that reads empty or unsubstituted; never put a `${user_config.*}` string in a shell command), and you print the report line it prints. Procedure and what the page shows: [`<plugin-root>/reference/rendered-view.md`](../../../reference/rendered-view.md). A pasted `page-input` block follows its "Reader input". The plan view's choices are the `data-rv-choice` selects in `<plugin-root>/skills/plan/templates/plan-view.html`; when `page-input.mjs` cannot run, Read that one file for them, and never search the plugin directory.

If 2–4 named alternatives surfaced during the stress-test, present them side by side via `AskUserQuestion` when the plugin's `use_ask_user_question` user config (resolved in SKILL.md "Step 5: Present for Approval"; unexpanded or empty means off) is on, numbered inline prose otherwise. For open-ended approval (single proposal, no alternatives) use prose.

## After approval: branch-name check and handoff

**After approval. Branch-name check:** verify the branch name matches the approved scope before handing off. Take the suggested name from the consumer's branch convention when one is declared (a branch-name rule in `CONTRIBUTING.md`, `AGENTS.md`, `CLAUDE.md` or `.claude/rules/`, a branch-name check in its CI, or `worktree_branch_naming` in `docs/conventions/source-control.yaml`), with its prefixes and shape; with none declared, use `<type>/<topic-slug>`. Before naming the branch, read each of those sources that exists (every file under `.claude/rules/` and the CI workflow files included) and name the file the convention came from: "none declared" means each was read and holds no branch-name rule, not that `docs/conventions/` is absent.

| Current branch | Action |
|----------------|--------|
| The repository's default branch (gathered above; when unknown, `main` or `master`) | Advise a new branch before implementing, so the work can be reviewed before it reaches the default branch. Suggest `git checkout -b <name>` with the name derived as below; the person decides whether to switch |
| Auto-generated or placeholder name | Suggest the rename to a name derived as below; let the user execute unless the environment is isolated (worktree or remote session), where renaming directly is safe |
| Matches the consumer's convention, or with none declared a conventional prefix (`feat/`, `fix/`, etc.) | OK. No action needed |
| Any other name the person chose | OK. Name the convention it departs from in one line, if one is declared; do not suggest a rename |

Derive `<type>` from plan content: new capability → `feat/`, bug fix → `fix/`, restructuring → `refactor/`, tooling/maintenance → `chore/`, docs-only → `docs/`, tests-only → `test/`, build config → `build/`, performance → `perf/`. A declared convention's own prefix for that kind of change replaces it (`feature/` where the convention names `feature/`).

**After approval:** suggest the consuming environment's implementation workflow (a skill like `/implementation:implement` (if enabled) if it ships one, otherwise structured inline execution reading PLAN.md). If implementation diverges from the plan, chain back to `/planning:plan review` to re-plan rather than pushing through a broken approach.
