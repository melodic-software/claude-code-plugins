# When work stops for the owner

The owner's rule, 2026-10-27, verbatim, with reason 3 as the owner reworded it on 2026-10-28:

<!-- spellchecker:off -->
> "I (the human) should only ever be in the loop or involved via signals like needs-human / needs-decision labels if there is 1. A change in original intent/vision 2. Something comes up during implementation (things don't always go to plan, new findings while doing the actual work) that alters intent/vision or the primary design 3. A real HIGH/CRITICAL security or cost risk, as defined in section 3. Everything else needs to move through the factory floor, the conveyer belt autonomously once work has been deemed agent ready and intent/vision have been translated, expressed and codified in the work item contract. Any changes from that intent/vision are what require my intervention."
>
> "Any actual security risks, like tokens/secrets being leaked, things that would compromise my accounts, $$$, etc. particularly if the repository is public."
<!-- spellchecker:on -->

| Reason | Label | Lane that decides |
|---|---|---|
| Original intent or vision changes, or the item cannot answer an intent question | `needs-owner-decision`, `Flags: intent` | Intake triage ([`intake-triage.yml`](../../../.github/workflows/intake-triage.yml)) |
| A finding during implementation alters intent, vision or the primary design | human-gated role label (`needs-human` by default) | The lane doing the work: `work-loop`, `work-resolve-issue`, or pr-verify once address-feedback's [round cap](../../conventions/pr-pipeline/README.md#loop-caps) is spent |
| A HIGH or CRITICAL security issue, such as leaked tokens or secrets, an account compromise, or real money at risk (the repository is public) | human-gated role label for an existing weakness; `needs-owner-decision`, `Flags: security` for work whose result would carry one | Intake triage for issues; the security review lane for pull requests |
| Anything that can bill the owner | human-gated role label, `Flags: cost` | Intake triage for issues; the pr-merge lane's cost hold for pull requests, which clears only on an owner cost decision comment that quotes the owner verbatim ([the cost hold](../../conventions/pr-pipeline/README.md#the-local-babysit-lane)) |

Before a security concern is raised as a question, a plan or a stop, it names the surface that runs
today, or that the work would ship, and is exposed, and in what mode. With none, it is recorded in one line with the condition
that would make it matter, and nothing is asked.

A choice of means or a design detail is none of these reasons: the lane doing the work decides it
on evidence, as the owner's standing direction "Decide from evidence" says. The issue lane's pre-edit pushback reaches the owner only when the run
names `cause: intent` (or `intent-change`), a hold code (`security-risk`, `cost-risk`,
`design-change`, `intent-change`) in its reason or its cause, or a `host-run` or `attended` code
followed by text naming a security risk (owner decision 2026-10-29); a pushback opening with such
a code and no security risk takes that code's route. Any other pushback goes back through intake
triage once, whose own intent, security and cost rules decide whether it stops
([`stop-routes.json`](../../../.github/scripts/work-resolve-issue/stop-routes.json)
`pushback-means`, `retries: 1`); a second one fails. A pushback whose words (its reason, its
summary or a not-done item) or cause name a security risk marks its intake comment `security`;
when that intake round is spent, it holds for the owner as `security-risk`. The mark does not
carry over to later runs: intake triage re-judged it before admitting the issue again.
