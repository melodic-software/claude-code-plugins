---
bump: patch
---

### Fixed

- Strengthened `/source-control:commit` to explicitly refuse `--no-verify` and `core.hooksPath` overrides even when asked to bypass a rejecting hook, and to stop after committing and point to `/source-control:pull-request` when push or PR creation is also requested.
