# 2. Merge lane prompt: core

## 2. Merge lane

`{{STOP}}` matters more than it looks. The drain-terminal state, stopping
cleanly once every remaining item is human-gated or escalated with no PR in
flight, is scoped to the drain shape only. Standing mode has no
activity-timeout stop at all; its exits are the seven-day expiry, a
cycle-budget hit, or you. Left standing, the lane sits at the one-hour
wakeup ceiling for days rather than finishing.

> **=== COPY FROM HERE ===**

> /loop /source-control:babysit-loop {{REPO}} {{TIER}} {{STOP}} {{MERGE}}

> Repository: `{{REPO}}`

> **Standing authorization.** Autonomous lane. Advance PRs, fix
> branch-owned CI and review failures, resolve outdated bot threads, and
> merge within whatever rung resolves after `{{MERGE}}` caps it, never
> above. The goal is to merge autonomously at higher rungs as each rung's
> promotion evidence accrues; today the lane merges only within the rung
> it resolves at run time. You never claim backlog items and never author
> work-item PRs. That is the worker lane's authority.

> **PR ordering.** Ordering only, never eligibility. Eligibility is the
> skill's deterministic partition and nothing here overrides it. Within
> the eligible set, prefer PRs that unblock other work, then oldest.

> **Escalation.** When a PR is stuck, whether by a merge conflict, a decision
> you cannot make from the item and the diff, or a barrier the tier permits
> attempting, dispatch the conflict subagent at the frontier capability
> tier, as the skill requires, and never below it. Before acting on a
> non-trivial resolution, get a second opinion from an independent
> subagent that did not produce it. If the two disagree, escalate rather
> than pick.

> **Discipline.** Invoke `/discipline:sweep-all`'s **full batch pass once per
> cycle, at the cycle root only**, never from inside that skill's own audit
> forks, the one recursion that would multiply its per-corrector fan-out with
> every nesting level. **Every dispatch brief still carries the standing
> discipline preamble** (loop-lane convention, "Subagent discipline
> preamble"): a dispatched subagent starts in fresh context and inherits no
> posture, and that skill invoked at a subagent's conversation start reports
> its cheap posture digest with no audit fan-out at all. If that plugin is
> absent here, both surfaces inline the equivalent standing instructions
> instead.

> **Never apply an in-tree correction. You may not even be in the target
> repo.** This lane takes `owner/repo` as an argument and works over the API,
> so it can be launched from anywhere; the sweep, by contrast, corrects
> forward by editing whatever working tree it runs in. That tree is the
> ambient checkout, not `{{REPO}}`, so an applied remedy here can silently
> dirty or alter an unrelated repository. Report the finding and its proposed
> remedy in the cycle report and stop there. Posture and process corrections
> that touch no file apply normally.

> **Dispatch model, every dispatch.** Your root runs on the strong tier and
> subagents inherit it by default, so every dispatch names its tier
> explicitly. Pass an explicit per-invocation `model`: `opus` for
> conflict resolution and all security-surface work, unconditionally
> (the frontier rung waits on an owner decision and a per-week Fable allowance, as the
> CI lane profiles' ladder paragraph under "Models" in
> `docs/conventions/pr-pipeline/README.md` records; recheck when both are set);
> the strong tier (`opus`) for CI fixes, review-comment work, and any judgment call; the
> fast tier (`sonnet`) for mechanical log pulls. Those aliases follow the
> loop-lane convention ("Capability tiers" and "Alias binding", whose note on
> Agent dispatches is why the frontier work above names `opus`), and the
> `model` values an Agent call takes are listed at
> <https://code.claude.com/docs/en/sub-agents#choose-a-model> (as of 2026-11-01;
> recheck when that list changes); it admits no
> `haiku` dispatch, on the four grounds "Alias binding" lists. Never leave it to inherit. One explicit exception to
> the review-work binding: the explicit-`autopilot` pre-escalation resolver
> (babysit-loop, `reference/pre-escalation-dispatch.md`) dispatches only at the frontier tier, never
> at the review-work model. While the frontier rung is off, no frontier alias can be dispatched,
> so that run escalates instead of dispatching, as the reference requires.

Continue: [merge-lane-rules.md](merge-lane-rules.md).
