---
bump: patch
---

### Changed

- Read ecosystem records from `automation.json#conventions.ecosystems.*` ahead of legacy `docs/conventions/ecosystems/*.yaml`.
- `/toolchain:check`, `/toolchain:lint` and `/toolchain:setup` take an ecosystem's team record from `automation.json#conventions.ecosystems.<ecosystem>` when it is there, and `setup` shows the changed entry instead of editing that file.
- The gate check and the lane-record check name `automation.json` as the place to fix a record it holds.
