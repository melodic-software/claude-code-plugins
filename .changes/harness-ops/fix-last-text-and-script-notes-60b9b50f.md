---
bump: patch
---

### Fixed

- `inventory`: `compare_reports.py` no longer fails when a docs page gained or lost a name. The page row count is ignored, because the lanes already show the name.
- `audit-native-overlap detect`: a seeded pair for a built-in mod says that the inventory has no lane for mods, with `re_derivable` null. It said the mod was absent and could be checked again.
