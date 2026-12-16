---
bump: patch
---

### Fixed

- **The `audit-fix-personal-writing-proposes` eval accepts a replacement that quotes the whole phrase.** Its `offers-replacement-text` grader now passes a proposal such as `"in order to feel my teeth again" becomes "to feel my teeth again"`, which it used to mark as a miss.
