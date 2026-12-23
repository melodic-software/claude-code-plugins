---
bump: minor
---

### Changed

- `/harness-config:audit` reports a missing `Bash(git push *)` ask rule as information instead of an error or warning. Missing force-push and hard-reset deny rules are still errors.
- The `AGENTS.md` advisory in `/harness-config:audit-instructions` no longer names the removed `cutover-check` action.
