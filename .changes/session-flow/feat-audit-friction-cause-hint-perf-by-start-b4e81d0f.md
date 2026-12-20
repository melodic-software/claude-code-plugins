---
bump: minor
---

### Added

- `audit-friction`: `aggregate()` now reports `perf.rate_limit_stops` summing `rate_limit.types` values per session (with overlap, record-vs-incident, and missing-`rateLimitType` caveats documented in `SKILL.md`).
- `audit-friction`: `mine --by-start` drops sessions with a missing start or starting before `--since` so adjacent windows partition sessions without double-counting, while keeping default overlap selection unchanged.

### Fixed

- `audit-friction`: `cause_hint()` now classifies `prompt-approved` events by `reason_code` (`hook*` -> `hook-ask`, `safetyCheck` -> `safety-check`, `workingDir` -> `outside-working-dirs`, `classifier*` -> `classifier-ask`, `rule*` -> `ask-rule`, preserving prior heuristics when `reason_code` is absent), carries `reason_code` and the asking hook's name on `prompt-approved` events and into the `cause` group key, and documents routing in `reference/classes.md`. The collector digest changes; re-collect stored friction records so older records pick up `reason_code` and asking hook names.
