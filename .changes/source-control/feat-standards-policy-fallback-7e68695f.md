---
bump: minor
---

### Changed

- The convention resolver that `/source-control:setup check` runs also reads the commit convention that the repository named by `standards_repository` ships, from a local checkout. The check warns when that checkout is missing.
