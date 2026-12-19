---
bump: patch
---

### Fixed

- `inventory`, `audit-native-overlap`: write `claude-inventory.json` and `overlap-candidates.json` under plugin data, not the working directory.
- `plugins`: `reset-refresh.sh` deletes its own run directories older than 14 days and offers to remove `moved/` after a passing terminal run; `sync-run.sh` keeps the newest 20 journals.
- `behavior-probes`: results default under plugin data via `--results-root`, keeping the newest 10.
- `control-claude-code`, `inventory`: remove lockfile-hash installs left unused.
