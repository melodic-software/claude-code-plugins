---
bump: patch
---

### Changed

- `audit-performance`'s known-performance-issues reference adds the Claude Code 2.1.333 fixes as a version suspect (idle CPU from file watching, memory growth, freezes, input lag), a note that orphaned start-up shells and unretired background sessions below 2.1.333 are the product's own, and a Windows hook-startup bullet. The version table's heading drops "2.1.2xx" now that it spans later releases (#20289).
