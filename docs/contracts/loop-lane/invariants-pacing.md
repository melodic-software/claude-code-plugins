# Loop-layer invariants: pacing and convergence

Every loop lane holds these, whatever single-pass mechanic it wraps.

**Stop shapes.** A lane runs in one of two shapes: *standing* (idle backs off toward longer wakeups;
no activity-timeout stop) or *drain* (stops when its backlog is empty). Drain carries a **terminal
state**: when every remaining open item is human-gated or escalated and no PR is in flight, the lane
reports and stops cleanly rather than idling forever. Without it, an overnight drain deadlocks on
the first unanswered escalation. An issue in a cordoned milestone
([escalation-owner-cost-and-phase.md](escalation-owner-cost-and-phase.md), "The phase's zero") is not
backlog to either exit; a repository without `admission-rules.json` has no cordoned milestones.

A standing lane is additionally bounded by the `/loop` launch surface's **expiry**, which we treat
as binding both launch shapes ([consumers-table.md](consumers-table.md)), idle backoff notwithstanding: a `/loop` or recurring scheduled
task created on Claude Code 2.1.330 or later runs up to 30 days while its session keeps running, and
one created before 2.1.330 still ends at 7 days. Pointer: when the expiry matters, fetch the
[2.1.330 changelog entry](https://code.claude.com/docs/en/changelog#2-1-330) and
[Recurring task expiry](https://code.claude.com/docs/en/scheduled-tasks#recurring-task-expiry) live; the
changelog entry governs where the two disagree on the figure. As of: 2026-11-21. Recheck trigger: a Claude Code release note changes `/loop` expiry. A standing lane
therefore requires a relaunch owner, today always the operator, for whom `harness-ops` `lanes`
`restart` is a one-command path (operator-initiated by contract; see
[invariants-cycle-budget.md](invariants-cycle-budget.md)). The lane records its loop-started timestamp in its telemetry comment's durable-state block
([invariants-telemetry-collision.md](invariants-telemetry-collision.md), "Durable loop state") so the
approaching expiry is visible ahead of time, and an expiry hit is handled exactly like the
cycle-budget hit in [invariants-cycle-budget.md](invariants-cycle-budget.md): a restart-request into that block, then a clean stop.

**Self-pacing.** A lane paces itself through `/loop` with the interval omitted; Claude schedules the
next iteration with `ScheduleWakeup`, and no lane expects an operator to call it. Idle raises the
delay toward the ceiling. Pointer: for the delay bounds and who calls the tool, see
[Let Claude choose the interval](https://code.claude.com/docs/en/scheduled-tasks#let-claude-choose-the-interval)
and the `ScheduleWakeup` row of the [Tools reference](https://code.claude.com/docs/en/tools-reference).
The self-pacing section the `source-control:babysit-prs` skill owns is the worked precedent.

**The prompt runs fresh; the session does not.** Each cycle re-sends the lane's prompt verbatim into
the **same** session, so "runs fresh every time" describes the prompt and never the context: a lane
prompt never assumes a fresh one, and what carries forward also degrades, since auto-compaction
summarizes earlier history in place rather than preserving it (the `harness-ops:lanes` skill owns the
mechanism).

**Forge writes converge on rerun.** Every step that writes to the forge (a label, comment, branch or
pull request) leaves the same forge state when it runs again after a stop at any point: it reads
the current forge state first, compares it with the state it is meant to leave, and writes only the
difference. The reason is that lanes restart and are re-dispatched: a budget hit, an expiry, a
crash or a later dispatch reruns a step whose earlier run may have stopped partway, and a step
that writes from what an earlier run intended rather than what the forge holds now duplicates a
comment or undoes a later change. Restart adoption under
[invariants-telemetry-collision.md](invariants-telemetry-collision.md) and
[escalation-record-write-contract.md](escalation-record-write-contract.md) (its "One record per newly filed escalation" rule) are cases of this
rule (pstack's `make-operations-idempotent` principle). Reading first covers a rerun that follows a
stop, not two runs that overlap; [operator-steering-confirm.md](operator-steering-confirm.md) and [`posting-lanes.md`](posting-lanes.md)
own that case.
