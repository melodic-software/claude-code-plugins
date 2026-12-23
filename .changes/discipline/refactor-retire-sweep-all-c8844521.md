---
bump: minor
---

### Removed

- **Breaking:** `/discipline:sweep-all` is retired, with its write-guard hook, its scripts and the options `batch_exclude`, `batch_promote`, `batch_demote` and `sweep_all_write_guard_enabled`. Run the corrector you need by name; a saved value for a removed option does nothing.
- **Breaking:** `/discipline:do-your-research` no longer takes `full`, and the `research_deep_verification` option is gone. The fan-out tier always sends the load-bearing claims to fresh-context subagents and resolves the rest inline. Use `tiered` where you used `full`.

### Changed

- The `strict` verification level runs `/discipline:do-your-research`'s fan-out tier over the claims that carry the decision, not over every claim.
- `/discipline:setup check` reports one personal option, `lever_scope`.
