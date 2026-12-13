---
bump: patch
---

### Fixed

- **`setup`: the per-script tool list names python3 where the plugin needs it.** It now lists `assemble.sh`, `finding-identity.sh validate-record` and `restatement-scan.py` as needing python3, and the probe sentence also names `rule-inventory.sh`, which skips its declared rows without `awk`.
