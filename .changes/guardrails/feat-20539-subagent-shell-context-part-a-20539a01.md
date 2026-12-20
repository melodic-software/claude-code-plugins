---
bump: minor
---

### Changed

- `subagent-shell-context`: extended the `SubagentStart` guidance line with literal non-expanded git paths, sequential discard/overwrite ordering (never in the same parallel batch as a prerequisite), and `run_in_background`/Monitor instead of foreground `until` loops, and decoupled those non-`cd` clauses from `block_cd_prefix_enabled` so they still reach subagents when the `cd`-prefix guard is off (#20539).
