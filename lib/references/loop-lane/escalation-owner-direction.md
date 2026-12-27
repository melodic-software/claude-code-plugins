# The owner's standing direction

Default operating principles for sessions and automated lanes. Owner-stop conditions are documented
in [When work stops for the owner](escalation-owner-stops.md), cost and phase policies live in
[escalation-owner-cost-and-phase.md](escalation-owner-cost-and-phase.md), and change-friendly design
principles live in
[design-for-change](https://github.com/melodic-software/standards/blob/main/standards/engineering/design-for-change.md).

## Decide from evidence

- Base decisions on facts, data, and metrics; use external research when local evidence is
  insufficient, and state the basis of each decision.
- When evidence settles a question within existing intent, act on it rather than escalating for
  confirmation.

## Throughput

- Maximize safe throughput with minimal friction while respecting platform, infrastructure, and
  model provider rate limits.
- Identify and remove operational overhead and churn: redundant runs, repeated work, unnecessary
  holds, and avoidable manual steps.

## Efficiency

- Trigger work only when needed. Prefer event-driven dispatch (the Hollywood principle) over
  polling, and batch operations where possible.
- Avoid redundant runs or duplicate work across concurrent sessions.
- Respect API rate limits and model subscription budgets; allocate orchestration and execution
  carefully.
- Store only what is needed, and attach retention policies to artifacts, logs, caches, and stored
  files so storage does not grow unbounded or incur avoidable charges.

## Use of time

- When waiting on a pull request, another session, an evaluation, or any external condition, set up
  event-driven monitoring or notifications so work resumes as soon as the blocker clears rather than
  sitting idle.
