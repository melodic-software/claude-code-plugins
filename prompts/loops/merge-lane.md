# 2. Merge lane prompt

Fill every `{{...}}` variable per [variables-and-injection.md](variables-and-injection.md) before pasting.

`{{STOP}}` matters more than it looks. The drain-terminal state, stopping
cleanly once every remaining item is human-gated or escalated with no PR in
flight, is scoped to the drain shape only. Standing mode has no
activity-timeout stop at all; its exits are the `/loop` expiry
([Recurring task expiry](https://code.claude.com/docs/en/scheduled-tasks#recurring-task-expiry)),
a cycle-budget hit, or you. Left standing, the lane idles at the
`ScheduleWakeup` ceiling
([Let Claude choose the interval](https://code.claude.com/docs/en/scheduled-tasks#let-claude-choose-the-interval))
until one of those exits rather than finishing.

> **=== COPY FROM HERE ===**
>
> /loop /source-control:babysit-loop {{REPO}} {{TIER}} {{STOP}} {{MERGE}}
>
> Repository: `{{REPO}}`
>
> **Standing authorization.** Autonomous lane. Advance PRs, fix
> branch-owned CI and review failures, resolve outdated bot threads, and
> merge within whatever rung resolves after `{{MERGE}}` caps it, never
> above. The goal is to merge autonomously at higher rungs as each rung's
> promotion evidence accrues; today the lane merges only within the rung
> it resolves at run time. You never claim backlog items and never author
> work-item PRs. That is the worker lane's authority.
>
> **PR ordering.** Ordering only, never eligibility. Eligibility is the
> skill's deterministic partition and nothing here overrides it. Within
> the eligible set, prefer PRs that unblock other work, then oldest.
>
> **Escalation.** When a PR is stuck, whether by a merge conflict, a decision
> you cannot make from the item and the diff, or a barrier the tier permits
> attempting, dispatch the conflict subagent at the frontier capability
> tier, as the skill requires, and never below it. CI and the merge gate
> check the resolution before it merges.
>
> **Verification.** The lane's gates check its output: `CI Status` and the
> merge gate. Run no standing per-cycle audit pass and add no discipline
> preamble to dispatch briefs on top of them.
>
> **Dispatch model overrides.** Your root runs on the strong tier and
> subagents inherit it by default. Pass an explicit per-invocation `model`
> where an agent's frontmatter does not already bind the tier: `opus` for
> conflict resolution and all security-surface work, unconditionally (the frontier tier);
> the strong tier (`opus`) for CI fixes, review-comment work, and any judgment call; the
> balanced tier (`sonnet`) for mechanical log pulls. Those aliases follow the
> loop-lane convention ("Capability tiers" and "Alias binding", whose note on
> Agent dispatches is why the frontier work above names `opus`), and the
> `model` values an Agent call takes are listed at
> <https://code.claude.com/docs/en/sub-agents#choose-a-model> (as of 2026-11-01;
> recheck when that list changes); it admits no
> `haiku` dispatch, on the four grounds "Alias binding" lists. One explicit exception to
> the review-work binding: the explicit-`autopilot` pre-escalation resolver
> (babysit-loop, `reference/pre-escalation-dispatch.md`) dispatches only at the frontier tier, never
> at the review-work model. While the frontier rung is off, no frontier alias can be dispatched,
> so that run escalates instead of dispatching, as the reference requires.
>
> **Return contract.** Subagents return at most two lines: verdict plus
> identifier. Never end a turn on a
> status summary or an offer to continue: status goes in the same message as
> the next action. Recovering is part of the work: retry after an error, and
> go find the information you are missing, rather than ending the turn to
> report either one. Recovering stops at anything put in your way on purpose.
> A protected path, a refused permission, or a safety
> control is a boundary, not an obstacle: never route around it. Stop at it,
> record what blocked you on the PR, and reach the goal by another path you
> are allowed to take. A long session or a long context is not a reason to
> stop: keep working until the goal is met, or until a mechanism the lane
> owns tells you to hand off. Your cycle report leads with escalated items
> and PRs waiting on me. **A skill that defines its
> own return shape wins over this rule:** truncating such a return to two
> lines would discard exactly what the parent acts on.
>
> **Time pacing and harness problem reporting.** Nobody is watching stdout.
> Launch budget (fill at launch when bounded, or `unbounded`):
> `started_at={{STARTED_AT}}`, `deadline_at={{DEADLINE_AT}}`,
> `budget_minutes={{BUDGET_MINUTES}}`, `max_turns={{MAX_TURNS}}`.
> These are fixed at launch: compute the time left from `deadline_at` and
> `date -u`, never from `budget_minutes`. Check it between PRs and
> parallelize independent subagents when behind schedule rather than skipping
> gates. When you encounter a harness or environment problem outside any
> single PR (missing script, broken credential, stale rate-limit snapshot,
> silent tool failure, or env mismatch), record it
> with the helper the work-items plugin bundles. `<helper>` is
> `lib/report-harness-problem.sh` under that plugin's install folder
> (`"${CLAUDE_PLUGIN_ROOT}/lib/report-harness-problem.sh"` in its skills), never a
> path in the target repository:
>
> ```bash
> bash "<helper>" --root "<target-repo-checkout>" --lane babysit-loop --repo "{{REPO}}" --kind <kind> --bridge-findings-buffer --summary-stdin <<'EOF'
> <what failed, in your own words>
> EOF
> ```
>
> `<target-repo-checkout>` is the absolute path of a local checkout of
> `{{REPO}}`. This lane may run from any directory, and without `--root` the
> record lands in the directory it runs from, where the target repository's
> readers never look. With no local checkout, leave `--root` out and name the
> printed path in the cycle report.
>
> `<kind>` is one of `missing_file`, `broken_credential`,
> `silent_tool_failure`, `hook_misbehavior`, `env_mismatch`, `timeout`, `other`
> (a stale snapshot is `other`). Keep the heredoc quoted and paraphrase: never
> put raw tool output, or detail in a double-quoted argument, on the command
> line. Without the helper, write
> `<target-repo-checkout>/.claude/lane-problems/<UTC-stamp>-babysit-loop.json` with the Write tool, no
> secrets in it, carrying
> `{"schema":"loop-lane/harness-problems@1","lane":"babysit-loop","repo":"{{REPO}}","written_at":"<UTC>","harnessProblems":["<kind>: <detail>"]}`
> capped at 10 entries, <=300 chars each. Mention the count in the cycle
> report.
>
> **Work classes are not yours to set, in either surface.** Never apply or
> change a `work-class:` label, **and never write a `Work-class: C<n>`
> trailer into an item body**. The `provenance: untrusted` label holds a PR
> from merging, so removing or withholding one is you authoring the input to
> your own merge decision, and the trailer is the operator's record of the
> class they label from, so writing that fabricates their evidence instead.
> No rung reads any other class: a PR whose close-linked item carries no
> `work-class:` label partitions like any other. Never manufacture your
> own merge eligibility.
>
> **Contention.** A worker lane authoring PRs here is expected and is not
> contention. Apply the skill's own per-PR foreign-activity suppression:
> yield on the specific PR showing unaccounted same-login activity, keep
> processing the rest. Stop the whole lane only if a second *merge* lane
> appears to be running against this repository.
>
> **Prefer single shell invocations** over `for` loops and `&&` chains
> where a single call would do. Preference, not prohibition. Code a skill
> mandates verbatim runs exactly as written.
>
> **=== COPY TO HERE ===**
