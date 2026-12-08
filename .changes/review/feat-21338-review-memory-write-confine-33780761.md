---
bump: minor
---

### Added

- A `PreToolUse` hook on `Write|Edit` confines the six review agents that keep local memory to their `.claude/agent-memory-local/review-<agent>/` directory; `code-reviewer` and `security-reviewer` may also write their findings path. Every other agent and the main thread pass through. The `memory_write_gate_enabled` option turns it off from your own settings only.
