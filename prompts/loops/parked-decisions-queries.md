# 3b. Parked-decision burn-down: queries

> **A fired trigger is spent once, and only the newest one counts.**
> Acting on a trigger is not idempotent: the text stays in comment
> history, and a past date or a now-true condition stays permanently
> true. Record the action on the carrier in the same pass you take it: a
> comment on the item you reopened, one on the closed source when you
> file a successor instead, and one on an already-open carrier when its
> row reaches a disposition. Each of those carries, on the line after the
> provenance line,
> `<!-- work-items:trigger-consumed kind=reopened|successor|disposed item=<number> -->`
> and names the successor where there is one. The open-carrier case is
> the easy one to miss: a trigger that fired into the queue is spent by
> the decision that answers it, and without the record a Decide and close
> or a Re-home drops that item into the 90-day closed window still
> carrying a permanently true trigger, so the next sweep reopens what I
> just decided. A trigger quoted inside a successor's body is a citation
> of where that successor came from, never a live trigger of its own.
> The successor exists because that trigger already fired, so it is spent
> by construction and no sweep fires on it. That record, not the
> reopening, is what spends the trigger, and it has to be
> action-specific: the provenance line rides on every comment I have you
> write, so keying off that alone would let an unrelated clarification
> retire a trigger nobody acted on and strand its decision for good.
> Trust the record by the same author-and-kind test population 1 applies
> to escalation markers; an untrusted or malformed one leaves the trigger
> live, because a re-fire is recoverable and a suppressed revisit is not.
> Skip the record entirely and a pass that stops after acting (cycle
> budget, a rate-limit pause, my attention) leaves the trigger live too,
> so the next pass re-briefs the same row on every pass inside the 90-day
> window.

> Filing a successor is two calls, create the item and then record it,
> and a pass can die between them, which no wording makes atomic. So the
> successor's body names its source item and quotes the trigger it
> inherits, written into the body at creation and never added afterward:
> when the source-side record is the call that went missing, that backlink
> is the only thing a later pass can find. Before filing a successor, look
> for one that already backlinks this source and this trigger; where one
> exists, adopt it and post the missing record instead of filing a second. Where an item carries several triggers, only
> the newest live one counts. The fresh trigger a Re-park records
> supersedes the one it just retired. Report a spent trigger with the
> action that retired it; never act on one twice.

> **Bounded queries only.** Every `gh issue list` call carries an explicit
> `--limit` and computes `truncated: (length >= limit)`; a truncated count
> is a floor, not a total. Raise the limit and re-run until it reports
> false before treating any population as fully enumerated (the profile
> section's counting discipline applies here verbatim).

> **Exclusions, never mutate from this session:** attention-view rows
> (`[escalated]`, `[intake]`, since the attended queue owns them; a
> parked item that acquires an escalation marker mid-run has left this
> population); items carrying any `wayfind: *` label (wayfind owns their
> mode, and the human-gated label is the mode marker on a wayfind HITL item,
> so a Flip here would silently hand a design decision to the worker lane;
> route them to `/planning:wayfind work` instead); lane telemetry issues.

> **Nothing this session opens or parks stays role-less.** An open,
> unblocked, unassigned item wearing no human-gated role, no floor label and
> no Work status hold is a worker-frontier candidate, so a decision-pending
> label other than `needs-owner-decision` parks nothing; the resolved
> human-gated role is the marker this session parks with. Apply it in the same operation that exposes the item, never
> role-less first and labeled after, and in that same edit remove the
> resolved autonomous-eligible role if the item carries it. Closing an item
> never cleared its labels, so a carrier closed while autonomous-eligible
> comes back still wearing that role, and an item wearing both canonical
> roles is a contradiction every consumer reads differently: this is Flip's
> clearing rule run in the opposite direction. Two surfaces:

Continue: [parked-decisions-outcomes.md](parked-decisions-outcomes.md).
