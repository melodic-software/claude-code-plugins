# When work stops for the owner

Once a work item is agent-ready, lanes proceed on their own. Work stops for the owner only for a
reason in the organization's [owner stop contract](https://github.com/melodic-software/standards/blob/main/standards/review/policy-defaults.md#owner-stop-contract),
the only list. This page says how a lane signals such a stop and which lane decides it.

| Reason in the contract | Hold signal (configured per consumer) | Lane that decides |
|---|---|---|
| Intent | Configured owner-decision hold (for example, `needs-owner-decision` or the tracker's human-gated role label); during implementation, the human-gated role label | Intake triage; during implementation, the lane doing the work |
| Hard to undo | Human-gated role label (`needs-human` by default, resolved via the tracker binding) | The lane doing the work (`work-loop`, issue-resolution lane, or verification once feedback rounds reach the configured [round cap](../pr-pipeline.md#loop-caps)) |
| Planned acceptance | Human-gated role label on the pull request, set before it is marked ready | The lane that opens the pull request |
| Security | Human-gated role label for an existing weakness; owner-decision hold for work whose result would introduce one | Intake triage for issues; the security review lane for pull requests |
| Cost | Human-gated role label or configured cost hold | Intake triage for issues; for pull requests, the configured merge-gate cost hold, which clears only on a recorded owner cost decision comment that quotes the owner's words verbatim |
| Standards and public voice | Owner-decision hold on an issue; human-gated role label on a pull request | Intake triage for issues; the lane doing the work for pull requests |

Before raising a security concern as a question, plan, or stop, name the concrete surface that runs
today (or that the work would ship), how it is exposed, and in what mode. Without a concrete
exposed surface, record the condition that would make it matter in one line and continue without
blocking.

A choice of implementation means or a routine design detail is not an owner stop: the lane doing
the work decides it on evidence, per
[The owner's standing direction](escalation-owner-direction.md#the-owners-standing-direction).
Pre-edit pushback from an implementation lane stops for the owner only when it declares a
reason of the contract through a configured stop code: `design` for a choice that is hard to undo,
`security`, `cost`, and `intent` for every other reason, which its summary then names. Any
other pushback routes back through intake triage up to the repository's configured retry limit,
where intake's intent, security, and cost rules decide whether to stop or re-admit the item;
exceeding that retry limit fails the run. A pushback whose reason, summary, or cause names a
security risk flags the intake round for security review and holds on a security stop if that retry
budget is exhausted; once intake triage re-admits the issue, that temporary flag does not carry over
to later runs.
