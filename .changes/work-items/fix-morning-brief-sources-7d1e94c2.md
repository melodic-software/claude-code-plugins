---
bump: patch
---

### Fixed

- `/work-items:morning-brief` confirms an empty agent-decided search against the issue listing before it says there are none, and reports `PARTIAL` without moving its bookmark when the listing does not agree.
- `/work-items:morning-brief` names the comment's author beside a `RECOMMENDED` line or a lane telemetry row it read from a comment.
