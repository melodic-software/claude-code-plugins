---
bump: patch
---

### Changed

- `/improvement:find`'s unattended dismissal-rate circuit breaker takes its per-signal tally (grouped by producer and dimension, deduplicated by `issue_ref`, minimum sample 10, rate against `find_dismissal_breaker_percent`) from `skills/find/scripts/dismissal-breaker.mjs` instead of counting by hand; a run whose breaker command fails files nothing.
