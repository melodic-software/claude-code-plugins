---
bump: minor
---

### Added

- `sweep-all`: add a structural `PreToolUse` write-deny guard (`hooks/sweep-all-write-guard.mjs`, `scripts/sweep-audit-guard.mjs`, option `sweep_all_write_guard_enabled`) that blocks `Write`, `Edit`, `NotebookEdit`, `MultiEdit`, and mutating `Bash`/`PowerShell` commands inside armed audit subagents (keyed by `agent_id`), paired with `verify-and-disarm` working-tree digest verification before main-thread corrections (#21606).
