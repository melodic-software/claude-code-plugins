---
bump: patch
---

### Changed

- Read ecosystem records from `automation.json#conventions.ecosystems.*` ahead of legacy `docs/conventions/ecosystems/*.yaml`.
- Provisioning replaces control characters in a prerequisite's name and refuses a lockfile path that holds one.
