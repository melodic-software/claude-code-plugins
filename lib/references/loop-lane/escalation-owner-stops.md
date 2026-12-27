# When work stops for the owner

Once a work item is agent-ready and its intent and vision are codified in the work-item contract,
lanes proceed autonomously. Work stops for human intervention only when one of the configured
owner-stop conditions below applies:

1. **Intent or vision change**: original intent or vision changes, or the work item cannot answer an
   intent question.
2. **Implementation-time design change**: a finding during implementation alters original intent,
   vision, or the primary design.
3. **HIGH or CRITICAL security or billing risk**: a concrete security risk (such as leaked tokens or
   secrets, or account compromise, especially in a public repository) or any change that can incur
   direct billing or paid spend.

| Reason | Hold signal (configured per consumer) | Lane that decides |
|---|---|---|
| Original intent or vision changes, or the item cannot answer an intent question | Configured owner-decision hold (for example, `needs-owner-decision` or the tracker's human-gated role label) | Intake triage |
| A finding during implementation alters intent, vision, or the primary design | Human-gated role label (`needs-human` by default, resolved via the tracker binding) | The lane doing the work (`work-loop`, issue-resolution lane, or verification once feedback rounds reach the configured [round cap](../pr-pipeline.md#loop-caps)) |
| A HIGH or CRITICAL security risk (leaked tokens or secrets, account compromise, or exposed financial risk) | Human-gated role label for an existing weakness; owner-decision hold for work whose result would introduce one | Intake triage for issues; the security review lane for pull requests |
| Anything that can incur direct billing or paid spend | Human-gated role label or configured cost hold | Intake triage for issues; for pull requests, the configured merge-gate cost hold, which clears only on a recorded owner cost decision comment that quotes the owner's words verbatim |

Before raising a security concern as a question, plan, or stop, name the concrete surface that runs
today (or that the work would ship), how it is exposed, and in what mode. Without a concrete
exposed surface, record the condition that would make it matter in one line and continue without
blocking.

A choice of implementation means or a routine design detail is not an owner stop: the lane doing
the work decides it on evidence, per
[The owner's standing direction](escalation-owner-direction.md#the-owners-standing-direction).
Pre-edit pushback from an implementation lane stops for the owner only when it declares one of the
four owner-stop causes (intent, design, security, or cost; exact stop or hold codes are configured
per consumer, such as `intent`, `design`, `security`, and `cost`, or matching hold codes). Any
other pushback routes back through intake triage up to the repository's configured retry limit,
where intake's intent, security, and cost rules decide whether to stop or re-admit the item;
exceeding that retry limit fails the run. A pushback whose reason, summary, or cause names a
security risk flags the intake round for security review and holds on a security stop if that retry
budget is exhausted; once intake triage re-admits the issue, that temporary flag does not carry over
to later runs.
