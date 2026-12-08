---
bump: patch
---

### Added

- `verify-load.sh` prints a `USAGE` row with the probe session's models, token counts, turns and duration, read from the CLI's JSON result, so each probe's cost is recorded next to its verdict.

### Fixed

- On an agent-reviewed `realign` run, a finding whose `Mechanics` field names a `drift` or `unverified` record gets no reviewer: it stays `pending` and is reported with those record ids.
