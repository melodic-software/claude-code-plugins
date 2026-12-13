---
bump: minor
---

### Added

- `/session-flow:audit-sessions` ships `scripts/observer_labels.py` for labeling observer findings, with three commands:
  - `sample` draws a stratified sample of `shown` and gate `observed` events. It holds at least 100 events, or all of them when fewer exist. Each route stratum gets at least 10 events (or all it has), and each rule key with 3 or more events gets at least 3. A gate unit is the first finding per command per session, with at most 10 per session. Each sampled event carries a weight back to the population.
  - `alpha` reports Krippendorff's α per labeled field, nominal or ordinal, with a bootstrap 95% interval, raw agreement and the decision tier.
  - `share` reports each value's share with its Wilson 95% interval, weighted to the population when given the sample. Values such as `unclear` can be kept out of the denominator.
- `reference/observer-label-guide.md` defines the judging fields and `would_change` for gate rows. It also covers the packet cut at the finding's time for `ideal_delivery`, and the α tiers that decide what a run's labels may change.
