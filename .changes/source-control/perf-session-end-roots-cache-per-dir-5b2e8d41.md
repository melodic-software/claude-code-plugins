---
bump: patch
---

### Changed

- The `session-end-release-claims` hook keeps one roots cache per working directory, for a day instead of an hour, so exits from sessions in different repositories, or more than an hour apart, no longer resolve the roots again. A rebuild removes other directories' caches older than a day.
