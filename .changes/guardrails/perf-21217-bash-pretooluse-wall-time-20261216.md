---
bump: patch
---

### Changed

- Run guardrails `PreToolUse` `Bash|PowerShell`, `PreSkillShellCommand` `Bash|PowerShell`, and `PreToolUse` `Bash|Monitor` rows directly under `"shell": "bash"` without a per-call `node` launcher, sourcing `run-guards.sh --closed` with a pure-bash plain-word parse fast path on `Bash|PowerShell` and front-checking `until`/`--watch`/`/dev/null` with shell builtins on `Bash|Monitor` (#21217).
