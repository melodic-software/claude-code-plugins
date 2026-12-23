---
bump: patch
---

### Changed

- The `statechart` command loads fewer modules at startup, and the covered-path check in `check.mjs` reads each wildcard pattern once; output is unchanged.
