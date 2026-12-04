# Escalation contract

A lane escalates by creating or labeling a tracker item that carries the **`needs-human` role
label**, resolved through the consumer's tracker binding (`config.role_labels` of the `tracker`
mapping in `<home>/work-items.yaml`) and
never compared as a string literal
([`label-taxonomy.md`](../../../plugins/work-items/reference/label-taxonomy.md#canonical-roles) owns
the canonical roles and the resolution). A machine-marked bot comment discriminates a
worker-*escalated* item from an operator-*parked* one. Both carry the same role label, so the marker,
not a second label, carries the distinction. No lane creates labels; the label set is IaC-owned.
The same step that files the escalation writes the local escalation record ([escalation-record-write-contract.md](escalation-record-write-contract.md)), the
deterministic channel for out-of-band notification.

The event classes that oblige escalation are governing policy owned by
[`guardrails.md`](../../../plugins/autonomy/reference/guardrails.md#escalation) (gate failure,
verification divergence, admission rejection, demotion, structural-plan approval, and
untrusted-provenance). An event class does not by itself stop work for the owner: each routes
to the lane that owns its follow-up (a failed gate or a verifier dissent to the lane doing the
work, a demotion to its fix issues through intake triage, the cell re-earning from run
evidence), an audited admission rejection stays final with any follow-up entering intake as a
new signal, and each carries the `needs-human` role label only for a reason or kept control
[When work stops for the owner](escalation-owner-stops.md) names. Structural-plan approval
stops only when the plan changes intent or the primary design; untrusted-provenance is a kept
trust control ([escalation-owner-cost-and-phase.md](escalation-owner-cost-and-phase.md)). The post-merge demotion alert
([`post-merge-file-demotion-issues.yml`](../../../.github/workflows/post-merge-file-demotion-issues.yml))
follows the record rules [#11022](https://github.com/melodic-software/claude-code-plugins/issues/11022)
set and the pr-pipeline "Demotion issue" rule
([the local babysit lane](../../conventions/pr-pipeline/README.md#the-local-babysit-lane)) states: a
red-main record carries no label, clears once main is green at a later commit, and is then closed
by the alert's `close-cleared` job; a canary,
revert or read-back record, which a green main does not clear, keeps `needs-human` only until it
lifts on its own lane-verifiable condition, when the alert's `close-cleared` job closes it and
removes the label; a fix or quarantine issue intake triage did not receive gets a marker comment
each later alert run retries, with no label; and a red-main record gets `needs-human` when a failing
check got no fix issue because it was over the cap or outside the name charset, which no retry can
file. This convention adds no second escalation channel; the telemetry comment ([invariants-telemetry-comment.md](invariants-telemetry-comment.md))
is where the lane reports, never the sole path when human action is required. The escalation record
write and the out-of-band notification section ([escalation-notifications-routing.md](escalation-notifications-routing.md)) are further ways to notify about the one
filed escalation, the fan-out posture the runner design
([`escalation.md`](../../../plugins/autonomy/reference/runner/escalation.md)) names, never a
second channel: the tracker item remains the single escalation of record.
