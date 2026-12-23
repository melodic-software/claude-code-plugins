---
bump: patch
---

### Fixed

- `/harness-ops:observability hooks` keeps the script name when redaction hides its folder path, so two slow hooks in one folder no longer share a label and a finding id. Two scripts with the same name in different hidden folders still do.
- `/harness-ops:observability` reports show the `Source:` line under the token tables, so an `all` report says how far back the store goes, and name `usage-tables.sh --session` for one session.
