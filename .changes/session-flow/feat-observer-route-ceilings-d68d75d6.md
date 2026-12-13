---
bump: minor
---

### Added

- Each observer check answer now names the rule's `source:` (its file and heading, or `conversation`) and an `urgency:` line (`now`, `next` or `digest`), with the rule for choosing one in the check prompt. A value that opens with one of those words counts as it; any other is recorded as `invalid`, and neither line fails the parse.
- New option `observer_route_ceilings` sets, per check category, the most urgent route a finding can take: `now`, `next`, `digest` or `band`. A finding's route is the lower of its ceiling and its urgency line; a missing or invalid line takes the ceiling. The default puts `decision`, `verification`, `process` and `instruction` at `now` and `request`, `skill` and `improvement` at `next`. One invalid pair drops the whole value to the default and writes an `option_invalid` row.
- A finding routed `band` goes to the ledger, the band and its usage row only and is never auto-sent. `next` and `digest` take effect with route delivery; until then they are delivered as before.
- At `observer_gate_refusals` 1 or more, a gate finding with urgency `next` or `digest`, or in a category whose ceiling is `band`, is recorded `observed` and the command runs.
- `shown` usage rows now carry `urgency` (`missing` when absent), `route`, the redacted `source` and a `ruleKey`; `observed`, `refused` and `deferred` gate rows carry `rule`, `evidence`, `source` and `urgency`.
