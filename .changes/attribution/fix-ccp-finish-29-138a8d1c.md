---
bump: patch
---

### Changed

- The audit scripts read a markdown file whose name contains `=`, with or without colons before it, escape control characters in their JSON, reject an impossible `--as-of` date, keep a valid team setting when a personal one is invalid, and score a golden set of any size.
