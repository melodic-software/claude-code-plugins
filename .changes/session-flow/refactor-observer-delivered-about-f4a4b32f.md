---
bump: patch
---

### Changed

- The session observer's internal delivery event now always carries the finding it delivered, so an `auto_sent` usage row takes its `category` and `key` from that event alone. The rows record the same values as before.
