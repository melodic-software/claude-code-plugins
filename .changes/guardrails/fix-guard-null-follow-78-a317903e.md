---
bump: patch
---

### Fixed

- Block attempts to follow `/dev/null` as a timer in Bash and Monitor. A timed read can leave each follower running after the reader exits.
