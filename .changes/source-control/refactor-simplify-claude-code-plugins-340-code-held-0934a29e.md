---
bump: patch
---

### Changed

- The babysit merge gate lists main's jobs once per queue removal and skips that read when a failed job has no line to compare; the rest is internal cleanup.
