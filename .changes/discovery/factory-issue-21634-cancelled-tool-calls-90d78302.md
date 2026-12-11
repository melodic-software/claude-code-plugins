---
bump: patch
---

### Fixed

- `transcript_reader.permission_event` now gives a tool call the person cancelled while it was in flight (`toolDenialKind: cancelled`) its own cause, `cancelled`, instead of `rule` or `user-rejected`.
