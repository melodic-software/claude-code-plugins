---
bump: patch
---

### Fixed

- A sign-in that one database refuses (4060 cannot open database, 40613 database unavailable) no longer counts toward the environment's breaker, nor resets or closes it; throttling and other transient sign-in errors still count. Before, reads of a few dropped databases opened the breaker and refused reads of every other database in that environment until the break ended.
