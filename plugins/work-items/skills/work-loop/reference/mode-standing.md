# Standing mode (default)

The lane keeps watching the backlog indefinitely. Idle cycles back the wakeup delay off toward the
longest delay `ScheduleWakeup` allows. The `/loop` expiry (its length: the pointer below) bounds a standing lane per the loop-lane
convention: `loop_started_at` in durable state makes the approaching expiry visible, and an expiry
hit writes a restart-request and stops the loop cleanly. This lane sets no cycle budget.

- **Pointer**: when sizing the idle backoff or the stale-heartbeat threshold, fetch
  [scheduled tasks § Let Claude choose the interval](https://code.claude.com/docs/en/scheduled-tasks#let-claude-choose-the-interval)
  live; when timing the expiry, fetch
  [§ Recurring task expiry](https://code.claude.com/docs/en/scheduled-tasks#recurring-task-expiry) and the
  [2.1.330 changelog entry](https://code.claude.com/docs/en/changelog#2-1-330) live; the changelog
  entry governs where the two disagree on the figure.

## Exit condition

A standing invocation **does not** stop when the drain snapshot is satisfied or when the
drain-terminal state is reached. On the first cycle where the drain snapshot would be satisfied,
on a snapshot `SKILL.md` step 1 counts as complete and never on an errored, truncated, or
unknown-completeness one, report the outcome
and **continue** with `ScheduleWakeup`. New intake arriving on a later cycle is swept on that
cycle, not left for a relaunch.

Standing exits are limited to:

- explicit user request (hard stop),
- a `/loop` expiry hit (restart-request + clean stop, per the convention),
- instance-collision detection (escalate + clean stop),
- or an unrecoverable configuration error (missing binding, rejected argument).

When the snapshot shows only human-gated or escalated items with no PR in flight
(drain-terminal shape), report that shape in the cycle report and keep looping. Standing mode
takes no status read ([snapshot-reads.md](snapshot-reads.md)), so the report says the shape comes
from labels only, per the tracker seam's "Reading an item's status"
([`tracker-seam.md`](../../../reference/tracker-seam.md)). The attended queue
owns those items; this lane idles with backoff rather than terminating.

## Post-snapshot intake report

On cycles that do not exit, the cycle report still names intake that arrived after the snapshot and
was left unworked when actionable work existed, per the convention's "reported, never chased"
rule. In standing mode there is always a next cycle, so that report is informational rather than a
final handoff.
