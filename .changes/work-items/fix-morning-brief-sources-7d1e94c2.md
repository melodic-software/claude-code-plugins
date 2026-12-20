---
bump: patch
---

### Fixed

- `/work-items:morning-brief` confirms an empty search for open agent-decided issues against the issue listing before it says there are none, and reports `PARTIAL` without moving its bookmark when the listing does not agree.
- `/work-items:morning-brief` says where a `RECOMMENDED` line comes from, the issue body or a comment and its author, and names the author of each lane telemetry comment. A line with text only before the marker is shown when no line has text after it.
