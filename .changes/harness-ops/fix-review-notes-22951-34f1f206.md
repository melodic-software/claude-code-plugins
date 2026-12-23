---
bump: patch
---

### Fixed

- `/harness-ops:observability hooks` keeps each script name when redaction hides the folder path, so two slow hooks in one folder no longer share a label and a finding id.
- `/harness-ops:observability` reports show the `Source:` line under the token tables, so an `all` report says how far back the store goes, and name `usage-tables.sh --session` for one session.
