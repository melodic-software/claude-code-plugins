---
bump: patch
---

### Fixed

- Hardening: the `audit` scripts `check-plugin-drift.sh` and `check-hook-coverage.sh` no longer look up a marketplace folder in the settings, or a plugin folder in a marketplace catalog, whose path starts with two slashes or backslashes. They report it as not checked: the drift report skips that marketplace, and the hook inventory lists its plugins as `NOT-CHECKED` and is partial.
