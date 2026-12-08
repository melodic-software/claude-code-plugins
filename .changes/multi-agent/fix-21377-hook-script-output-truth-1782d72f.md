---
bump: patch
---

### Fixed

- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.
- `parse-board` writes its sidecar with one row per line instead of 2-space pretty JSON, so the board reader takes in a large table in fewer Reads.
