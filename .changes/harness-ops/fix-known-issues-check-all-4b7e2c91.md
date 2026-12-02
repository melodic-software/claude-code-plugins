---
bump: patch
---

### Fixed

- `known-issues check-all` treats only a `COMPLETED` close as fixed. A duplicate close now moves tracking to the canonical issue, and a not-planned close keeps the workaround. Before, every closed issue was re-categorized `fixed` with a proposal to remove its workaround.
- `known-issues check-all.sh` falls back to the marketplace-qualified data directory (`harness-ops-<marketplace>`, or `harness-ops-inline` outside the plugin cache) when `CLAUDE_PLUGIN_DATA` does not name harness-ops, matching `registry_manager.py`. Before, it wrote scratch to an unqualified `harness-ops` directory.
- `registry_manager.py update` takes `--title`, so a title that drifted from GitHub can be corrected, and `check-all` compares titles.
