---
bump: patch
---

### Changed

- `/harness-ops:inventory` reads a settings, manifest or marketplace file that is not a JSON object or not UTF-8 as absent instead of stopping, and reports the live version of a plugin that has several cached versions.
