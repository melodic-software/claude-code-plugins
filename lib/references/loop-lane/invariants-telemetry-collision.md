# Loop-layer invariants: telemetry and instance identity: collision

**Instance-collision detection.** Partitioning is correct only while ids are distinct, so a
collision is detected rather than assumed away. This binds every lane that carries a durable-state
block; the attended queue, which carries none, is bound by the marker partition alone. Its operator
is present by definition, so an id collision there surfaces to a human in the same pass. The durable
state block carries `lane_instance`, a
per-session random `writer_nonce`, an ISO-8601 UTC `heartbeat_at` rewritten every cycle, and
`paused_until`. At cycle start, after reading its own block:

- `writer_nonce` matches mine: this is ordinary continuation.
- `writer_nonce` differs **and** the block is stale (`heartbeat_at` older than **2 hours**, and past
  `paused_until` when set): a previous session of this same instance restarted or died. Adopt the
  block, write my nonce, continue. This is the ordinary restart path. Two hours is twice the
  one-hour `ScheduleWakeup` delay ceiling (Pointer:
  [Let Claude choose the interval](https://code.claude.com/docs/en/scheduled-tasks#let-claude-choose-the-interval);
  as of 2026-11-15; recheck trigger: that section changes the ceiling), so a healthy lane at
  maximum idle backoff can never look stale.
- `writer_nonce` differs **and** the block is fresh: **another live lane is using my instance id.**
  Write nothing to the block, escalate per [escalation.md](escalation.md) (role label + machine-marked comment), and stop the
  loop cleanly.

`paused_until` is not the rate-limit latch and does not replace it: the latch says *do not claim
work*, `paused_until` says *no heartbeat is expected before this time, so do not treat the stale block as a dead lane*. A lane entering a rate-limit pause
writes it before pausing, so a paused lane is never adopted as a dead one. Detection runs before any
write, so an id collision degrades to a stopped lane rather than silently clobbered durable state.

**Adopting the partition (one-time).** No pre-existing comment matches an instance's new sentinel,
so the first cycle after adoption posts a fresh block from defaults. That is intended and fails
closed. The legacy
un-suffixed comment is left in place and **never adopted, edited, or tombstoned by a lane**: its
marker names no writer, so no instance can prove it owns it, and a lane that adopted it would
reintroduce exactly the shared-comment clobber this rule removes. Retiring it is an operator action.
Until then it remains readable, and stale: `morning-brief` will show it aging past the staleness
threshold, because nothing is writing it.

**Durable loop state.** Conversation context is lossy across compaction, so a lane persists its
adaptive-cap streak counter, its rate-limit-warning latch, its consecutive-no-progress counter, its
cycle count, and its instance-identity fields in a machine-readable block of its own telemetry
comment ([invariants-telemetry-comment.md](invariants-telemetry-comment.md)), and re-reads them at
each cycle start. Every counter in the block is
**per-instance**, because each measures the experience of one lane instance, which averaging two
instances' experience into one block never did.
