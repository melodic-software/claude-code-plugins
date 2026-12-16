---
bump: patch
---

### Fixed

- **`/discipline:do-your-research` no longer skips a requested fan-out under `light` or `off`.** The 0.32.1 sentence that had a `tiered` or `full` run under those levels build its ledger and mark each item `verification: skipped (<level>)` is removed, so a `full` request dispatches its subagents again.
