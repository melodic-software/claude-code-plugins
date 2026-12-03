# Owner hold labels and admission stops: admission and standing direction

Intake admission refuses `attended` and `host-run` alike, parked at Work status confirmed, and adds
`host-run` itself when every done-when item is one an unattended lane run cannot perform, none is a
paid eval, and nothing else refuses, waits or holds the issue. It adds `host-run` the same way to a
size-split sub-issue whose patch is over the scan job's cap, which a builder session takes.
Admission does not read the paths an issue names: a resolve-issue run whose change needs a path
the issue lane cannot push stops with `patch-protected-path`, which adds `host-run`
(`stop-routes.json`); `needs-session` stays the queue for pull requests pr-unblock stops on. It maps an
elaboration's `External state: manual (...)` line to `attended`; a resolve-issue run that reaches
such a step stops with the `manual-external` code, which routes to `attended`
([Attended work](../../conventions/pr-pipeline/README.md#attended-work)). An issue that mixes
such items with items the lane can do also parks at `status: confirmed`, with no `host-run`, for
elaborate.mjs to split in the same intake run; refused for that reason only by work-unblock's
admission, outside an intake run, it parks at Work status needs-triage, so the triage sweep sends it
to intake first: no person answers a split. Every intake hold for a person
(`needs-owner-decision`) names its owner reason in a `stop-reason lane=intake-triage` marker.

A session does not hold a pull request that a lane already judges (a Dependabot tier, the security
review lane's verdict), or ask the owner about it, on its own concern. It routes the concern to that lane's owner as an issue,
and labels the pull request only for a HIGH or CRITICAL risk it can evidence (a published advisory
or malicious-package report, a leaked secret, a compromised publisher).

## The owner's standing direction

The owner's standing direction for every session and lane, 2026-10-28, verbatim. Section 2 is
quoted in [When work stops for the owner](escalation-owner-stops.md), sections 3 and 10 (2026-10-29)
are quoted in [escalation-owner-cost-and-phase.md](escalation-owner-cost-and-phase.md), and section 6 is
[design-for-change](https://github.com/melodic-software/standards/blob/main/standards/engineering/design-for-change.md).

<!-- spellchecker:off -->
> **1. Decide from evidence**
>
> - Decide on facts, data and metrics; use /discovery:research when a question needs outside sources. State the basis of each decision.
> - When the evidence settles a question, act on it. Do not ask me.
>
> **4. Throughput**
>
> - Aim for the highest throughput with the least friction that is safe, within GitHub, infrastructure and Claude rate limits.
> - Find and remove overhead and churn: redundant runs, repeated work, needless holds and manual steps.
>
> **5. Efficiency**
>
> - Trigger work only when needed. Prefer events (the Hollywood principle: "don't call us, we'll call you") to polling, and batch where possible.
> - No redundant runs or duplicate work across sessions.
> - Respect GitHub API rate limits and Claude API/OAuth subscription limits; spend time, orchestration and execution carefully.
> - Store only what is needed. Give every artifact, log, cache and stored file a retention policy so nothing grows unbounded, above all where it could cost money.
>
> **7. Use of Time**
>
> If you're waiting on a PR, another session, an eval, or anything that you report as "YOU" waiting on: Make sure you have proper monitoring so you don't waste time and can immediately do your work as soon as it is unblocked/ready.
<!-- spellchecker:on -->
