---
bump: patch
---

### Fixed

- `/harness-config:audit-pass` no longer refuses a finding whose claim binds a parameter holding spaces, such as the `/harness-config:audit` engine's `missing-pattern:Bash(git push --force *)`. A claim holding whitespace now passes when it opens with a lowercase claim id, a `:`, and a parameter starting right after the `:`, so those config-lane findings reach the report instead of dropping to `skipped`. Prose is still refused, including a one-word lead such as `Note: some prose` or `note: some prose`, and `finding_id` and `group` hash the claim as before.
