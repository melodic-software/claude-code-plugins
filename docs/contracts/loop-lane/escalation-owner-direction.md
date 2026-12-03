# The owner's standing direction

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
