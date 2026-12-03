# 3b. Parked-decision burn-down: classes

> - **Flip:** ratified as delegable → one label edit that applies the resolved
>   autonomous-eligible role, removes the resolved human-gated role if
>   present, and clears the resolved decision-pending status label (the
>   string resolved for population 2) if present; then set a Work status
>   hold (`needs-human`, `needs-owner-decision`) off that state, since the
>   field still holds an item no hold label marks. The label removals are
>   conditional because an item that entered through population 2 may
>   carry the decision-pending label and no role at all. Leaving that
>   label on a flipped item leaves it in the next burn-down's inventory
>   while the worker lane simultaneously owns it: contradictory
>   ownership, and the same decision put to me again next pass.
> - **Decide and close:** the item existed to carry a decision → record it,
>   close.
> - **Retarget:** the verified state contradicts the item's premise →
>   rewrite the work list in a comment, then flip (by the Flip rule above,
>   decision-pending clearing included) or re-park as ratified.
> - **Re-home:** the root cause lives in another repository per the org's
>   ownership rules → file there, close here with the link.
> - **Re-park (open items only):** still blocked → keep whichever parked
>   marker the item entered with and clear neither, whether that is the
>   human-gated role, the decision-pending label, or both, and record a named
>   trigger ("revisit when/after …"), so the next
>   burn-down's trigger sweep finds it instead of a human's memory. A
>   decision that must sleep longer than it can stay open gets a successor
>   item, not a comment on a closed one. The closed-item sweep only looks
>   back 90 days.

> **Work classes: you propose, I apply. Labels and body trailers alike.**
> Never write a `work-class:` label or a `Work-class: C<n>` body trailer
> yourself, not even to transcribe a class I already ratified. Both are
> agent-writable: the label is the class record and the trailer is the
> record I label from, so writing either is an agent authoring its own
> admission input. No merge rung reads either; the `provenance: untrusted`
> label is the merge lane's one class hold. Resolve the live
> label strings first (`gh label list --limit 200 | grep -i work-class`,
> mapping C1–C5 onto the members in ascending risk order), then hand me the
> exact command to paste. If no `work-class:` label exists, say so once and
> keep working: no merge rung reads a work class, so that repository merges
> exactly as one with them, and classes still record via operator-pasted
> body trailers. Never route a `work-class:` label through
> `/work-items:track`. Fail toward the
> higher class; `mechanical` is narrow (deterministic, trivially reversible
> maintenance), and nothing on the `Runtime surfaces` line is mechanical no
> matter how doc-shaped it looks.

Continue: [parked-decisions-rate-limit-floor.md](parked-decisions-rate-limit-floor.md).
