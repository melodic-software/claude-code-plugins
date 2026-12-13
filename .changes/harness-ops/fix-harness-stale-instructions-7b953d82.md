---
bump: patch
---

### Fixed

- **`audit-performance`: the concurrency-ceilings `trap` names its one flag.** It said "these flags" beside three variables, though only `CLAUDE_CODE_EXPERIMENTAL_OBSERVER_AGENTS` is truthiness-gated; it now names that flag and says the two numeric caps are compared as integers, so no value or unsetting disables either.
- **`audit-performance`: the `history.jsonl` note no longer says no sweep covers it.** The age sweep leaves it, but one documented configuration trims it, so the note now points at the kept-paths row before anyone says it grows forever.
- **`audit-performance`: `--subprocess-timeout` says what it governs.** The help text and the skill's escape-hatch line now say it applies only to the spawn-cost baseline; the `claude --version` and `ps` probes keep their own 20 s limit.
