# Plan Review Mode

Spoke for `/planning:plan`. Read this file when the skill is invoked with the `review` argument.

When invoked with `review`:

1. Identify the plan in the current conversation (most recent plan, proposal, or design)
2. Evaluate against the [plan template](plan-template.md). Is anything missing?
3. Check alignment with the consuming project's conventions (its `CLAUDE.md` and rules)
4. Assess whether the blast radius was properly evaluated
5. Within appetite? When the Brief records an appetite, check the plan's scope fits it ([context/create.md](create.md) Step 2 "Appetite fit")
6. Present findings: what's strong, what's missing, what needs revision

This is complementary to `/planning:devils-advocate`. Review checks completeness and convention alignment; stress-test checks assumptions and failure modes.

## Re-plan after a divergence

When `review` is invoked after implementation diverged or stopped (a Major divergence, a falsified load-bearing assumption, a divergence note in the invocation), re-plan instead of only judging completeness:

1. Read `DEVIATIONS.md` beside PLAN.md in the memory slice with the Read tool, or the divergence note the invocation carries. Name each entry that drives the re-plan.
2. Re-check that the phases still serve the Brief's `### Problem` and `### Goal`, and say so in one line of the re-presented plan that names the Problem; mark each `### Load-bearing assumptions` row the entries falsify by starting its Assumption cell with `FALSIFIED <date>:`.
3. Revise the affected phases. When `## Plan` does not open with a `### Behavior` list, add one ([plan-template.md](plan-template.md) "Criterion ids") and a `**Delivers:**` line to each phase that builds a behavior. Route every change that displaces a user answer or adds an external effect through [context/create.md](create.md) "Plan changes after the Brief"; append a dated scope-change note for the rest ([context/handoff.md](handoff.md) "Mid-flight pivots").
4. Stress-test the revised plan from Step 3: resolve `plan_stress_test` for its mode there, then run Steps 3b and 4 as that value sends it. Run the Step 4.7 outcome gate, then re-present it at Step 5 for approval, with the Problem line from item 2 near the top. Implementation resumes only after that approval. On approval, change each `FALSIFIED <date>:` mark to `RETIRED <date>, re-plan approved:`, keeping the row as history.
