---
bump: patch
---

### Fixed

- A git-hook check that cannot create its temp directory now says the check did not run and how to fix `TMPDIR`, instead of passing silently.
- The verification level reader labels its invalid-value fallback as the floor for an invalid or unparsable value, not the default.
