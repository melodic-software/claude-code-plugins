---
bump: major
---

### Removed

- **BREAKING: the `audit-native-overlap` skill is gone**, with its verdict store. Whether to keep a component that a built-in surface overlaps is a decision for a person: write it in the `## Boundary` section of that component. `/harness-ops:inventory` still lists the built-in surfaces to compare with. A repository that keeps such a store (`records.json` and its generated page) can delete it; nothing reads it now.

### Changed

- `/harness-ops:changelog` reports a replace row to you for a decision to keep or replace the component, and records it as `nominated` in the ledger, as before.
- `discover-surfaces.sh` no longer lists the verdict store.
