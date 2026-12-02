---
bump: patch
---

### Fixed

- `scan` and `handoff-verify` check each ancestor directory's protections once per pass instead of once per descendant, and `scan` validates policy hints once instead of once per entry. On a 44,946-entry checkout on Windows the scan went from 106 s to 34 s with identical protections and hints on every entry.
