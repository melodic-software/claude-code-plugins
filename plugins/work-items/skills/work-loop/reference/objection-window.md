# Objection window at admission

A rung of the admission gate in [`../SKILL.md`](../SKILL.md), run after the in-flight precondition
and before the hard gates. It applies to a candidate carrying an objection window comment, and to one
whose comments could not all be read.

Triage posts an "Objection window until `<UTC>`" comment when a consumer turned the window on
(`/work-items:triage`'s `triage_objection_window_hours`, resolved there with its layer reported).
Its first line is `<!-- work-items:objection-window until=<end> -->`
([`../../triage/context/apply-outcome.md`](../../triage/context/apply-outcome.md), "Objection
window comment"). A comment is a window comment only when that marker is its first line; the same
text anywhere else in a comment is ignored. Read the newest window comment from the seam's
configured write identity; one from any other author is ignored, so the candidate has no window. The gate reads the end time from the
marker, so a setting changed later does not move a window already posted. The lane never waits on
a window.

When the comment read fails, cannot be parsed, or comes back truncated with no saved full copy to read
in parts, the gate cannot rule out a window or a later objection, whatever the comments it did return
show: skip the candidate this cycle, with no dispatch, escalation or label change, and list it in the
cycle report as `objection window unread: #<item> (<reason>)`. The reason is `rate limit` for a
rate-limit error, otherwise the HTTP status of a failed request. When there is neither, it is one of
`timeout`, `network`, `auth`, `parse`, `incomplete` (truncated) or `error`. It is never raw command
output. The read has failed when the provider command has, whatever a later command in its pipe
returned. A rate-limit error also stops the run's provider calls until the reset
([`../../../reference/tracker-seam.md`](../../../reference/tracker-seam.md), "Gotchas"), and a candidate
whose comments that stop left unrequested is unread too, for the same reason. An unread candidate
stays actionable work in view for the no-progress detector, so a read that keeps failing while nothing
else moves reaches the stall escalation.

With every comment read, check in this order:

1. **Human objection**, open window or not: a comment posted after the marker by a person, and not
   already answered by a later `lane=work-loop` escalation marker on the item. An escalation
   marker answers an objection only when the seam's configured write identity posted it, as with
   the window marker; the same marker text from any other author is an ordinary comment, so a
   pasted marker cannot cancel an objection (and, posted by a person, is itself an objection).
   A comment answers that escalation, as `/work-items:attend-queue` writes its answers, and is not
   a new objection, only when all of these hold: it was posted after the newest such marker, and
   that marker is newer than the window comment; it was posted before the latest application of
   the autonomous-eligible role label (its `at` in the labeler precondition's `label-provenance`
   read), which that read reports as trusted; and its author is that application's `actor`. Any
   other comment in that span, from another person or after an older marker, is an objection. A
   person here is an
   author that is not the seam's write identity and is not a bot account (the tracker reports its
   user type as `Bot`, or its login ends in `[bot]`). What a comment says never makes it not a
   person's: an AI disclaimer in it
   ([`../../../reference/ai-disclaimer.md`](../../../reference/ai-disclaimer.md)) is text anyone
   can type, so it is never evidence of a lane author. Step 5 escalates the item as
   `kind=escalated`, whose one-line question names the objecting comment, and it leaves the
   autonomous frontier. The cycle report lists it as `objection: #<item> -> escalated`.
2. **Window still open** (`<end>` after the cycle-start time): skip the candidate this cycle. It is
   not dispatched or escalated, and none of its labels change. It is not actionable,
   so it neither counts toward nor resets the no-progress streak. The cycle report lists it as
   `objection window open: #<item> until <end>`.
3. **Window over**, or no marker: continue with the rest of the gate.
