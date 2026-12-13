---
bump: patch
---

### Added

- `/session-flow:audit-sessions` now watches three transcript keys the session observer's harness checks read: the hook timing (`durationMs`) on hook attachments, each Stop hook's `command` in the Stop hook summary, and the organization id on `credential_org` entries. When no record of the newest Claude Code version carries one, the report lists it under Drift as `canary-lost`, a sign that the observer's hook latency check has gone quiet or that account switches now show as prompt-prefix changes. The loss alone does not change the report's status, since no audit metric reads these keys.
