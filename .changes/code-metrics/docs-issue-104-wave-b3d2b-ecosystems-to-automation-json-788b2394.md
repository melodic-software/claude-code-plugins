---
bump: patch
---

### Changed

- Read ecosystem records from `automation.json#conventions.ecosystems.*` ahead of legacy `docs/conventions/ecosystems/*.yaml`.
- Warn when `automation.json` does not parse, with a FAIL row in `/code-metrics:setup check`, and name each YAML record that an `automation.json` entry shadows.
