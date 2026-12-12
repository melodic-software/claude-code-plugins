# Designing a new pipeline and versioning

Before a new lane, workflow or pipeline is built, its design answers seven questions, each in a line
of its plan or PR body, naming the mechanism that answers it:

| Question | What the answer names |
|---|---|
| What starts it? | The event that triggers a run; a schedule only where no event exists, with the reason ([invariants-pacing.md](invariants-pacing.md) "Self-pacing" for a session loop) |
| What does a run change? | The forge state or files it leaves, written so a rerun converges ([invariants-pacing.md](invariants-pacing.md) "Forge writes converge on rerun") |
| What starts the next run? | The event or wakeup that follows, and what stops the chain when there is nothing left ([invariants-pacing.md](invariants-pacing.md) "Stop shapes") |
| Where does a person re-enter? | The hold, label or queue a stopped item lands in, and who reads it ([escalation-owner-stops.md](escalation-owner-stops.md), [operator-steering-actions.md](operator-steering-actions.md)) |
| What stops a duplicate run? | The `concurrency:` group or atomic claim, listed in [`posting-lanes.md`](posting-lanes.md) when the lane posts |
| How does a person do what the agent does? | The manual way in beside each agent way in: a dispatch input, a label or a skill a person can run on the same item |
| What does it look like drawn? | A diagram with one lane per place a step runs (person, tracker, runner, git host, orchestrator, token broker), each step in the lane where it happens, not where it was decided, and the person's way in drawn |

A question the plan or PR body cannot answer is a gap to close before the build starts.

## Versioning

This contract is versioned in [`CHANGELOG.md`](CHANGELOG.md). A change to the topology, the
escalation contract, the tier vocabulary, or any loop-layer invariant is a major bump; additive
guidance is a minor bump.

**Recheck triggers** ([upstream-drift](../upstream-drift/README.md) owns the record shape and the
trigger discipline). Two. A firing that finds drift lands its outcome as a changelog entry; a
no-drift firing refreshes the record's as-of date in place, with no entry and no bump:

- Any new model on Claude Code's model page re-reads [capability-aliases-tiers.md](capability-aliases-tiers.md) and [capability-aliases-gaps.md](capability-aliases-gaps.md).
- Any change to this convention, or to a consuming lane, that relies on an upstream-pointed record
  re-reads that record's pointer first and refreshes its as-of date with the outcome.

The upstream surfaces these records point at, the `/loop` expiry (30 days for a loop created on
2.1.330 or later, 7 days for an older one), the `ScheduleWakeup` bounds, model-alias semantics,
and the rate-limit windows, move on a research-preview cadence. Where
re-verification finds drift, the changed value lands here as a recorded entry rather than silently
inside a lane body.
