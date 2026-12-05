---
bump: minor
---

### Changed

- The television's context band follows the zone the context-usage plugin publishes for the session (older zone words included) instead of its own percent thresholds. With context-usage absent, or its snapshot past `valid_until`, the band stays off.
