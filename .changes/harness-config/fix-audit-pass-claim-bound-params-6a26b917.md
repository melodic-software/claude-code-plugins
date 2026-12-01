---
bump: patch
---

### Fixed

- `/harness-config:audit-pass` no longer refuses a finding whose claim binds a parameter holding spaces, such as the `/harness-config:audit` engine's `missing-pattern:Bash(git push --force *)`. The guard now judges only the claim id before the first `:` for prose, so those config-lane findings reach the report instead of dropping to `skipped`. A claim whose id is empty or holds whitespace is still refused, and `finding_id` and `group` hash the claim as before.
