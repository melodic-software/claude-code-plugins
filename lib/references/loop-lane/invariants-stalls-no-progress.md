# Loop-layer invariants: stalls and usage sampling: no progress

**No-progress detector.** Every stall mechanism below the loop layer is per-PR or per-item, so a
lane cycling repeatedly with no aggregate progress goes undetected: each gate correctly declines to
spend a worker, and nothing counts the aggregate. Each unattended
lane (worker and merge; the attended queue is exempt, its operator being present by definition)
therefore persists a consecutive-no-progress counter, `no_progress_streak`, beside its other
durable counters in its telemetry comment's durable state block
([invariants-telemetry-collision.md](invariants-telemetry-collision.md), "Durable loop state"; a
counter absent from a re-read block counts as 0). What counts as a
qualifying progress event is lane-specific and defined in each lane body; the semantics here are
shared. A cycle whose cycle-start snapshot held actionable work for the lane and that ended with no
qualifying progress increments the counter; an idle cycle, with nothing actionable in view, leaves it
unchanged (idle is not stalled); any qualifying progress resets it to zero. A **held** cycle is a
third state and also leaves the counter unchanged: whenever the rate-limits floor ([rate-limits-binding-contract.md](rate-limits-binding-contract.md)) bars the lane
from claiming new work, the lane declines mutating work *by design*, so however much sits in its
snapshot, no qualifying progress was available to make. The **bar** is what the hold keys on, never
the pause window alone. A lane whose inlined floor latches that suppression in durable state stays
barred after the pause ends, and a latch no fresh healthy snapshot ever clears would otherwise trip
the threshold by itself. A held lane is not a stalled one, because guard suppression outlasting three cycles would
otherwise escalate a lane for obeying the guard exactly. Only cycles the lane was free to act in are
counted, so the detector measures a lane failing to move a queue it could have moved.
When an increment
brings the counter to the stall threshold, default **3** consecutive no-progress cycles (a lane
may expose the threshold as its own config key), the lane **escalates and keeps looping**, because a
stalled lane is usually a signal about the queue, not a reason to terminate. The stall escalation
rides [escalation.md](escalation.md)'s contract unchanged (role label + machine-marked comment), a loop-health signal on the
one channel, not a second channel and not a new guardrail event class. At most one stall escalation
per lane is open at a time: before raising one, the lane checks for an existing open stall
escalation authored by its own write identity (author-matched, so a third party's lookalike never
suppresses the signal) and raises nothing while one exists. The stall escalation itself is never a
qualifying progress event, so the detector cannot reset itself by escalating, and more generally,
a lane's own repeat attempt at the same still-unresolved blocker never qualifies either: the
detector measures the queue moving, not the lane retrying. When progress resumes while a stall
escalation is still open, the lane records the resumption as a comment on it and leaves the
disposition to the operator.
