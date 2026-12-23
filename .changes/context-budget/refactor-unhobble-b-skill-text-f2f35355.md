---
bump: minor
---

### Changed

- `/context-budget:audit` re-checks a lever against its docs when that lever's own trigger fires or its name is missing from the binary, not on every newer Claude Code version. `verify-catalogue` no longer prints `catalogue.verifiedAgainst`.
