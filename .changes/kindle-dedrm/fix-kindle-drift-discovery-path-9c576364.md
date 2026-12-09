---
bump: patch
---

### Fixed

- **`check-drift.sh` names where to find a revoked Kindle_Key_Finder zip URL.** When the pinned
  zip returns HTTP 403 or 404, the note now points the subscriber at the pinned tutorial article,
  with the techy-notes.com post sitemap as the fallback if that article has moved.
