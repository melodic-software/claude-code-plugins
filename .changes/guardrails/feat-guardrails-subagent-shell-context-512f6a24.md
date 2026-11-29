---
bump: minor
---

### Added

- `subagent-shell-context`, a `SubagentStart` hook that gives each subagent one line of context: run shell commands one per call with absolute paths and no `cd` prefix (`git -C <dir>`), the rule `block-cd-prefix` enforces. Subagents whose briefs a plugin or built-in agent wrote hit that block more often than main sessions. `block_cd_prefix_enabled` turns both off.
