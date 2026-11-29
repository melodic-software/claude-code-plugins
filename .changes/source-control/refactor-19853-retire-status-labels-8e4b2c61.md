---
bump: patch
---

### Changed

- With a Work status config, the pr-merge lane's capped close reads whether the linked issue is `agent-ready` from its Work status, and a hold label the config maps to a Work status option holds nothing, so a stale label neither restarts nor holds the issue.
