# Owner hold label

The human-gated role label marks an owner stop, and it means one thing (part of an owner decision,
2026-10-28):

| Label | Meaning | Who lifts it |
|---|---|---|
| human-gated role label (`needs-human`) | An owner decision: one of the reasons in [escalation-owner-stops.md](escalation-owner-stops.md) | A listed human, by answering; on a pull request a lane escalated, also a session acting on a recorded owner decision (below the table) |

On an issue, the holds live on its Work status field: `needs-human`, `needs-owner-decision`,
`needs-reporter-info` and `needs-spec` are field states (`models.issue-status` in
[`pr-pipeline.yaml`](../../../config/pr-pipeline.yaml)). A hold label such as `needs-human` or
`needs-owner-decision` still holds on top of the field, so a listed human lifts a hold by
changing the field and removing any hold label.

On a pull request, a recorded owner decision lifts a lane's escalation. When a lane put the
human-gated label on with a trusted escalation marker
([`escalation-marker.md`](../../../plugins/work-items/reference/escalation-marker.md)) and each
reason the escalation names is Intent or a design choice under Hard to undo (a disputed finding
that turns on what the change is meant to do included), a session removes the label once the
owner's decision covers every one of those reasons. In the same pass it comments on the
pull request with what the owner decided and when, in neutral words, and the escalation it answers,
then takes the resume step the escalation comment names. It quotes the owner only where the exact
wording matters. Where no recorded decision covers a reason, the label
stays the owner's to remove. The rule reaches no hold the owner keeps: an operator-parked item,
which carries no marker; an action outside the repository that cannot be undone; a stop for planned acceptance or for standards and public voice, which the
owner answers on the exact result; a review-lane hold
([Review-lane holds](../pr-pipeline.md#review-lane-holds)), whose
`critical-security` lift stays a listed human's and whose `cost` hold clears only on the owner
cost decision comment that ci-status's cost hold (`costHold` in
[`merge-holds.mjs`](../../../.github/scripts/pr-merge/merge-holds.mjs)) reads; a HIGH or CRITICAL
security stop; an item carrying `security: outside-actor`; and the
trust, credential, injection and merge-gate person holds in [escalation-owner-cost-and-phase.md](escalation-owner-cost-and-phase.md). ci-status cannot tell this removal from the owner's, since a session acts
under the owner's GitHub login: the comment makes the lift auditable, not provable.
The owner approved this on 2026-11-19.

`needs-session` is the session-builder queue, not an owner stop: a pull request stop on a change the
unattended lanes cannot make, such as a change to a protected path or a required check, goes to an
agent session, which removes the label once it has made the change.
