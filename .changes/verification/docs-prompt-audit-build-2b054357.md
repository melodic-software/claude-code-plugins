---
bump: patch
---

### Fixed

- /verification:confirm fix and refactor modes now give only the CONFIRMED, NEEDS WORK or NOT VERIFIED verdicts the verdict recorder accepts: a fix with an uncertain root cause, unchecked siblings or only a unit-level reproduction is NOT VERIFIED, and a refactor whose remaining untested gaps are below HIGH risk is CONFIRMED with each gap named. The settings reference no longer claims every key has a per-user option.
