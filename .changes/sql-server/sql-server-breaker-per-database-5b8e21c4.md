---
bump: patch
---

### Fixed

- A sign-in that one database refuses with a transient number (4060 cannot open database, 40613 database unavailable) no longer counts toward the environment's breaker, nor resets or closes it. Before, reads of a few dropped databases opened the breaker and refused reads of every other database in that environment until the break ended.
