---
bump: minor
---

### Added

- `/work-items:track release <item> --lease-comment-id <n>` ends a session's own lease early through the seam's `release` verb, so the item rejoins the frontier without waiting out the TTL.
