---
bump: minor
---

### Added

- `scripts/detect.mjs` has four new flags. `--signals-only` prints the project and config facts without calling the `claude` CLI. `--choices` prints which routes to use, offer or drop for each concern in place of the raw `routes` and `reachable`. `--account-tools false` drops routes that need an account. `--concern <id>` prints that one concern's row.
