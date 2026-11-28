---
bump: patch
---

### Fixed

- `/work-items:triage --ci` reads optional `split_parent` from `issue.json` so size-split children are triaged with their verified parent context in view without folding sibling items into the child.
