---
bump: patch
---

### Added

- `/session-flow:audit-sessions` drift runs now watch three transcript keys the session observer's harness checks read: the hook timing on `hook_success` attachments, each Stop hook's `command` in the Stop hook summary, and the organization id on `credential_org` entries. When a Claude Code release stops writing one, the drift run lists it as `canary-lost`, so a hook latency check that goes quiet, or an account switch misread as a prompt-prefix change, no longer goes unnoticed.
