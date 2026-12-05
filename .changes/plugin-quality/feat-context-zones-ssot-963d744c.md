---
bump: patch
---

### Changed

- The audit context-gate and the setup context-usage probe describe `scripts/context-zone.sh` as a generated copy of the shared `lib/context-zone.sh` reader: it prints the zone the context-usage module published, and `unknown` when the snapshot is absent or past its `valid_until`, and holds no band or staleness value.
- The zones drift suite checks the snapshot path and the `zone`, `valid_until` and `session_id` fields the reader reads instead of band values.
