---
bump: patch
---

### Fixed

- `known-issues check-all` treats only a `COMPLETED` close as fixed. A duplicate close now moves tracking to the canonical issue, and a not-planned close keeps the workaround. Before, every closed issue was re-categorized `fixed` with a proposal to remove its workaround.
- `known-issues check-all.sh` falls back to the marketplace-qualified data directory (`harness-ops-<marketplace>`, or `harness-ops-inline` outside the plugin cache) when `CLAUDE_PLUGIN_DATA` does not name harness-ops, matching `registry_manager.py`. Before, it wrote scratch to an unqualified `harness-ops` directory.
- `known-issues check-all` corrects a tracked title that drifted from GitHub. `check-all.sh` records each issue's title in a new `current_title` column of `check-all-results.tsv`, and `registry_manager.py update --title-from <results-file>` reads the title from there, so an issue title never passes through a shell command.
